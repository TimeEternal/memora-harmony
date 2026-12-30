interface OrbParticle {
  angle: number;
  radius: number;
  speed: number;
  size: number;
  phase: number;
}

interface PlasmaStateConfig {
  c1: number[];
  c2: number[];
  c3: number[];
  speed: number;
  amp: number;
}

/**
 * Exact 1:1 port of the Route B Fluid Plasma Orb from orb_ui_comparison.html.
 * Zero bezel, zero dark disc, zero border — bare translucent glowing plasma Canvas
 * with exact colors, screen compositing, core gradient, and 18 orbiting particles.
 */
@Component
export struct FluidPlasmaOrb {
  @Prop orbId: string = 'memora_orb';
  @Prop orbState: string = 'idle';
  @Prop orbSize: number = 64;
  @Prop showRipples: boolean = false;
  @Prop darkBackdrop: boolean = false;
  @Prop framedVessel: boolean = false;

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private timerId: number = -1;
  private isCanvasReady: boolean = false;
  private phase: number = 0;

  // Exact 18 orbiting micro-particles from orb_ui_comparison.html
  private readonly particles: OrbParticle[] = this.createParticles();

  private createParticles(): OrbParticle[] {
    const list: OrbParticle[] = [];
    for (let i: number = 0; i < 18; i++) {
      list.push({
        angle: (Math.PI * 2 * i) / 18,
        radius: 42 + (i % 4) * 6,
        speed: 0.4 + (i % 5) * 0.14,
        size: 1.5 + (i % 3) * 0.8,
        phase: i * 0.7,
      });
    }
    return list;
  }

  aboutToAppear(): void {
    this.startLoop();
  }

  aboutToDisappear(): void {
    this.stopLoop();
  }

  private startLoop(): void {
    if (this.timerId !== -1) {
      return;
    }
    this.timerId = setInterval(() => {
      const cfg: PlasmaStateConfig = this.resolveStateConfig();
      this.phase += 0.025 * cfg.speed;
      if (this.isCanvasReady) {
        this.drawFrame();
      }
    }, 25);
  }

  private stopLoop(): void {
    if (this.timerId !== -1) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
  }

  private resolveStateConfig(): PlasmaStateConfig {
    if (this.orbState === 'ask') {
      return {
        c1: [20, 184, 166],
        c2: [94, 234, 212],
        c3: [59, 130, 246],
        speed: 1.65,
        amp: 11,
      };
    }
    if (this.orbState === 'save') {
      return {
        c1: [244, 63, 94],
        c2: [251, 146, 60],
        c3: [168, 85, 247],
        speed: 1.65,
        amp: 11,
      };
    }
    if (this.orbState === 'thinking') {
      return {
        c1: [168, 85, 247],
        c2: [45, 212, 191],
        c3: [244, 63, 94],
        speed: 2.5,
        amp: 7,
      };
    }
    if (this.orbState === 'saved') {
      return {
        c1: [16, 185, 129],
        c2: [45, 212, 191],
        c3: [56, 189, 248],
        speed: 0.95,
        amp: 5,
      };
    }
    return {
      c1: [139, 92, 246],
      c2: [20, 184, 166],
      c3: [59, 130, 246],
      speed: 0.7,
      amp: 4,
    };
  }

  private rgba(rgb: number[], a: number): string {
    return `rgba(${rgb[0]},${rgb[1]},${rgb[2]},${a.toFixed(3)})`;
  }

  private drawBlob(
    cx: number,
    cy: number,
    baseR: number,
    t: number,
    color: number[],
    lobes: number,
    phaseOffset: number,
    amp: number,
    scale: number
  ): void {
    this.ctx.beginPath();
    const steps: number = 64;
    for (let i: number = 0; i <= steps; i++) {
      const a: number = (i / steps) * Math.PI * 2;
      const n: number =
        Math.sin(a * lobes + t + phaseOffset) * 0.55 +
        Math.cos(a * (lobes + 2) - t * 1.3 + phaseOffset) * 0.45;
      const r: number = baseR + n * amp * scale;
      const x: number = cx + Math.cos(a) * r;
      const y: number = cy + Math.sin(a) * r;
      if (i === 0) {
        this.ctx.moveTo(x, y);
      } else {
        this.ctx.lineTo(x, y);
      }
    }
    this.ctx.closePath();
    const grad: CanvasGradient = this.ctx.createRadialGradient(
      cx - 10 * scale,
      cy - 10 * scale,
      4 * scale,
      cx,
      cy,
      baseR + 18 * scale
    );
    grad.addColorStop(0.0, this.rgba(color, 0.92));
    grad.addColorStop(0.65, this.rgba(color, 0.42));
    grad.addColorStop(1.0, this.rgba(color, 0));
    this.ctx.fillStyle = grad;
    this.ctx.fill();
  }

  private drawFrame(): void {
    const unit: number = this.orbSize;
    if (unit <= 4) {
      return;
    }
    const cfg: PlasmaStateConfig = this.resolveStateConfig();
    const time: number = this.phase;
    const breath: number = this.orbState === 'idle' ? 1 + Math.sin(time * 1.4) * 0.045 : 1;
    const s: number = (unit / 146) * breath;
    const cx: number = unit / 2;
    const cy: number = unit / 2;

    this.ctx.clearRect(0, 0, unit, unit);

    // 1. Soft outer aura
    const aura: CanvasGradient = this.ctx.createRadialGradient(cx, cy, 12 * s, cx, cy, 68 * s);
    aura.addColorStop(0.0, this.rgba(cfg.c1, this.darkBackdrop ? 0.42 : 0.30));
    aura.addColorStop(0.6, this.rgba(cfg.c2, this.darkBackdrop ? 0.22 : 0.14));
    aura.addColorStop(1.0, 'rgba(0,0,0,0)');
    this.ctx.fillStyle = aura;
    this.ctx.beginPath();
    this.ctx.arc(cx, cy, 68 * s, 0, Math.PI * 2);
    this.ctx.fill();

    // 2. Layered screen-blended organic plasma blobs (exact Route B reference math)
    this.ctx.save();
    this.ctx.globalCompositeOperation = 'screen';
    this.drawBlob(
      cx + Math.cos(time) * 6 * s,
      cy + Math.sin(time * 1.1) * 5 * s,
      34 * s,
      time * 1.1,
      cfg.c1,
      3,
      0,
      cfg.amp,
      s
    );
    this.drawBlob(
      cx - Math.cos(time * 0.9) * 6 * s,
      cy + Math.cos(time) * 5 * s,
      32 * s,
      time * 1.35,
      cfg.c2,
      4,
      2.1,
      cfg.amp,
      s
    );
    this.drawBlob(
      cx,
      cy - Math.sin(time * 1.2) * 5 * s,
      29 * s,
      -time * 1.2,
      cfg.c3,
      3,
      4.2,
      cfg.amp,
      s
    );
    this.ctx.restore();

    // 3. Crisp luminous white-to-c2 core
    const core: CanvasGradient = this.ctx.createRadialGradient(
      cx - 5 * s,
      cy - 6 * s,
      2 * s,
      cx,
      cy,
      20 * s
    );
    core.addColorStop(0.0, 'rgba(255,255,255,0.92)');
    core.addColorStop(0.45, this.rgba(cfg.c2, 0.55));
    core.addColorStop(1.0, 'rgba(255,255,255,0)');
    this.ctx.fillStyle = core;
    this.ctx.beginPath();
    this.ctx.arc(cx, cy, 20 * s, 0, Math.PI * 2);
    this.ctx.fill();

    // 4. Exact 18 orbiting micro-particles
    const wobbleAmp: number = this.orbState === 'idle' ? 3 : 9;
    for (let i: number = 0; i < this.particles.length; i++) {
      const p: OrbParticle = this.particles[i];
      const ang: number = p.angle + time * p.speed;
      const rad: number = (p.radius + Math.sin(time * 2 + p.phase) * wobbleAmp) * s;
      const px: number = cx + Math.cos(ang) * rad;
      const py: number = cy + Math.sin(ang) * rad * 0.88;
      this.ctx.fillStyle = this.rgba(i % 2 === 0 ? cfg.c2 : cfg.c1, 0.72);
      this.ctx.beginPath();
      this.ctx.arc(px, py, Math.max(1.0, p.size * s * 1.15), 0, Math.PI * 2);
      this.ctx.fill();
    }
  }

  build() {
    Canvas(this.ctx)
      .id(this.orbId)
      .width(this.orbSize)
      .height(this.orbSize)
      .onReady(() => {
        this.isCanvasReady = true;
        this.drawFrame();
      })
  }
}
