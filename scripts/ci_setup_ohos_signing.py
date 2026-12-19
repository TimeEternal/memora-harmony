#!/usr/bin/env python3
"""Decode HarmonyOS signing bundle from CI secret and align SDK target version.

Reads:
  - OHOS_SIGNING_BUNDLE_B64: base64-encoded tar.gz containing:
      *.p12, *.cer, *.p7b, material/..., sign-config.json5 (referencing /tmp/ohos-signing/*)
  - DEVECO_SDK_HOME / HOS_SDK_HOME (optional, to auto-align targetSdkVersion)
"""

from __future__ import annotations

import base64
import io
import json
import os
import re
import shutil
import sys
import tarfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BUILD_PROFILE = ROOT / "build-profile.json5"
SIGN_DIR = Path("/tmp/ohos-signing")


def _strip_json5_trailing_commas(text: str) -> str:
    text = re.sub(r"//[^\n]*", "", text)
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.DOTALL)
    text = re.sub(r",(\s*[}\]])", r"\1", text)
    return text


def _detect_installed_sdk_version() -> tuple[str | None, int | None]:
    sdk_root_raw = os.environ.get("DEVECO_SDK_HOME") or os.environ.get("HOS_SDK_HOME") or ""
    if not sdk_root_raw:
        return None, None
    sdk_root = Path(sdk_root_raw)
    for rel in [
        "default/hms/ets/oh-uni-package.json",
        "default/openharmony/ets/oh-uni-package.json",
        "hms/ets/oh-uni-package.json",
        "openharmony/ets/oh-uni-package.json",
    ]:
        pkg = sdk_root / rel
        if pkg.exists():
            try:
                data = json.loads(pkg.read_text(encoding="utf-8"))
                ver = str(data.get("version") or "").strip()
                api = data.get("apiVersion")
                api_int = int(api) if api is not None and str(api).isdigit() else None
                if ver:
                    return ver, api_int
            except Exception:
                pass
    return None, None


def _align_sdk_versions(bp: dict) -> None:
    ver, api_int = _detect_installed_sdk_version()
    if not ver:
        print("[ci_setup_ohos_signing] Could not detect SDK version; keeping build-profile.json5 defaults.")
        return

    major = int(ver.split(".")[0]) if ver.split(".")[0].isdigit() else 0
    if major >= 26:
        parts = ver.split(".")
        target_str = ".".join(parts[:3]) if len(parts) >= 3 else ver
    elif api_int is not None:
        parts = ver.split(".")
        short_ver = ".".join(parts[:3]) if len(parts) >= 3 else ver
        target_str = f"{short_ver}({api_int})"
    else:
        target_str = ver

    print(f"[ci_setup_ohos_signing] Detected CI HarmonyOS SDK version={ver}, apiVersion={api_int} -> targetSdkVersion={target_str}")
    products = bp.get("app", {}).get("products")
    if isinstance(products, list):
        for prod in products:
            if isinstance(prod, dict):
                prod["targetSdkVersion"] = target_str
                if api_int is not None and api_int < 17:
                    prod["compatibleSdkVersion"] = target_str


def main() -> int:
    bp_raw = BUILD_PROFILE.read_text(encoding="utf-8")
    bp = json.loads(_strip_json5_trailing_commas(bp_raw))

    _align_sdk_versions(bp)

    bundle_b64 = (os.environ.get("OHOS_SIGNING_BUNDLE_B64") or "").strip()
    if bundle_b64:
        if SIGN_DIR.exists():
            shutil.rmtree(SIGN_DIR)
        SIGN_DIR.mkdir(parents=True, exist_ok=True)
        raw_tar = base64.b64decode(bundle_b64)
        with tarfile.open(fileobj=io.BytesIO(raw_tar), mode="r:gz") as tf:
            tf.extractall(SIGN_DIR)

        cfg_src = SIGN_DIR / "sign-config.json5"
        if not cfg_src.exists():
            raise RuntimeError("OHOS_SIGNING_BUNDLE_B64 missing sign-config.json5")

        dot_sign = ROOT / ".sign"
        dot_sign.mkdir(parents=True, exist_ok=True)
        shutil.copy2(cfg_src, dot_sign / "sign-config.json5")

        sign_obj = json.loads(_strip_json5_trailing_commas(cfg_src.read_text(encoding="utf-8")))
        configs = sign_obj.get("signingConfigs")
        if isinstance(configs, list) and configs:
            bp.setdefault("app", {})["signingConfigs"] = configs
            print(f"[ci_setup_ohos_signing] Injected {len(configs)} signingConfig(s) into build-profile.json5 and .sign/.")
    else:
        print("[ci_setup_ohos_signing] OHOS_SIGNING_BUNDLE_B64 not set; building unsigned artifact.")

    BUILD_PROFILE.write_text(json.dumps(bp, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    # Generate gitignored LocalEnv.ets from CI secrets (never echo raw URL to logs)
    server_url = (os.environ.get("MEMORA_SERVER_BASE_URL") or "https://your-memora-api.example.com").strip().rstrip("/")
    aws_region = (os.environ.get("MEMORA_AWS_REGION") or "us-east-1").strip()
    local_env_path = ROOT / "entry" / "src" / "main" / "ets" / "config" / "LocalEnv.ets"
    escaped_url = server_url.replace("'", "\\'")
    escaped_region = aws_region.replace("'", "\\'")
    local_env_path.write_text(
        "// Auto-generated in CI from GitHub Actions Secrets (gitignored).\n"
        f"export const LOCAL_SERVER_BASE_URL: string = '{escaped_url}';\n"
        f"export const LOCAL_AWS_REGION: string = '{escaped_region}';\n",
        encoding="utf-8",
    )
    has_custom_url = bool((os.environ.get("MEMORA_SERVER_BASE_URL") or "").strip())
    print(f"[ci_setup_ohos_signing] Generated LocalEnv.ets (custom_endpoint={has_custom_url}).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
