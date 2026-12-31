package com.timeeternal.memora.ui.components

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

private data class OrbParticle(
    val angle: Float,
    val radius: Float,
    val speed: Float,
    val size: Float,
    val phase: Float
)

private data class PlasmaConfig(
    val c1: Color,
    val c2: Color,
    val c3: Color,
    val speed: Float,
    val amp: Float
)

/**
 * Exact 1:1 Jetpack Compose Canvas port of Route B Fluid Plasma Orb (FluidPlasmaOrb.ets).
 * Screen-blended 3 organic plasma blobs + luminous core + 18 orbiting micro-particles.
 */
@Composable
fun FluidPlasmaOrb(
    orbState: String = "idle",
    orbSize: Dp = 64.dp,
    darkBackdrop: Boolean = false,
    modifier: Modifier = Modifier
) {
    val cfg = remember(orbState) {
        when (orbState) {
            "ask" -> PlasmaConfig(
                Color(20, 184, 166), Color(94, 234, 212), Color(59, 130, 246), 1.65f, 11f
            )
            "save" -> PlasmaConfig(
                Color(244, 63, 94), Color(251, 146, 60), Color(168, 85, 247), 1.65f, 11f
            )
            "thinking" -> PlasmaConfig(
                Color(168, 85, 247), Color(45, 212, 191), Color(244, 63, 94), 2.5f, 7f
            )
            "saved" -> PlasmaConfig(
                Color(16, 185, 129), Color(45, 212, 191), Color(56, 189, 248), 0.95f, 5f
            )
            else -> PlasmaConfig(
                Color(139, 92, 246), Color(20, 184, 166), Color(59, 130, 246), 0.7f, 4f
            )
        }
    }

    val particles = remember {
        List(18) { i ->
            OrbParticle(
                angle = (2f * PI.toFloat() * i) / 18f,
                radius = 42f + (i % 4) * 6f,
                speed = 0.4f + (i % 5) * 0.14f,
                size = 1.5f + (i % 3) * 0.8f,
                phase = i * 0.7f
            )
        }
    }

    var phase by remember { mutableFloatStateOf(0f) }
    LaunchedEffect(cfg.speed) {
        var lastNs = 0L
        while (true) {
            withFrameNanos { ns ->
                if (lastNs != 0L) {
                    val dt = ((ns - lastNs) / 1_000_000_000f).coerceIn(0f, 0.05f)
                    phase += dt * 1.15f * cfg.speed
                }
                lastNs = ns
            }
        }
    }

    Canvas(
        modifier = modifier
            .size(orbSize)
            .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
    ) {
        val unit = size.minDimension
        if (unit <= 4f) return@Canvas
        val t = phase
        val breath = if (orbState == "idle") 1f + sin(t * 1.4f) * 0.045f else 1f
        val s = (unit / 146f) * breath
        val cx = size.width / 2f
        val cy = size.height / 2f

        // 1. Soft outer aura
        drawCircle(
            brush = Brush.radialGradient(
                0f to cfg.c1.copy(alpha = if (darkBackdrop) 0.42f else 0.30f),
                0.6f to cfg.c2.copy(alpha = if (darkBackdrop) 0.22f else 0.14f),
                1f to Color.Transparent,
                center = Offset(cx, cy),
                radius = 68f * s
            ),
            radius = 68f * s,
            center = Offset(cx, cy)
        )

        // 2. Layered screen-blended organic blobs
        drawPlasmaBlob(cx + cos(t) * 6f * s, cy + sin(t * 1.1f) * 5f * s, 34f * s, t * 1.1f, cfg.c1, 3, 0f, cfg.amp, s)
        drawPlasmaBlob(cx - cos(t * 0.9f) * 6f * s, cy + cos(t) * 5f * s, 32f * s, t * 1.35f, cfg.c2, 4, 2.1f, cfg.amp, s)
        drawPlasmaBlob(cx, cy - sin(t * 1.2f) * 5f * s, 29f * s, -t * 1.2f, cfg.c3, 3, 4.2f, cfg.amp, s)

        // 3. Crisp luminous white-to-c2 core
        drawCircle(
            brush = Brush.radialGradient(
                0f to Color.White.copy(alpha = 0.92f),
                0.45f to cfg.c2.copy(alpha = 0.55f),
                1f to Color.Transparent,
                center = Offset(cx - 5f * s, cy - 6f * s),
                radius = 22f * s
            ),
            radius = 22f * s,
            center = Offset(cx, cy)
        )

        // 4. Exact 18 orbiting micro-particles
        val wobbleAmp = if (orbState == "idle") 3f else 9f
        for (i in particles.indices) {
            val pt = particles[i]
            val ang = pt.angle + t * pt.speed
            val rad = (pt.radius + sin(t * 2f + pt.phase) * wobbleAmp) * s
            val px = cx + cos(ang) * rad
            val py = cy + sin(ang) * rad * 0.88f
            val color = if (i % 2 == 0) cfg.c2 else cfg.c1
            drawCircle(
                color = color.copy(alpha = 0.72f),
                radius = maxOf(1.2f, pt.size * s * 1.15f),
                center = Offset(px, py)
            )
        }
    }
}

private fun DrawScope.drawPlasmaBlob(
    cx: Float,
    cy: Float,
    baseR: Float,
    t: Float,
    color: Color,
    lobes: Int,
    phaseOffset: Float,
    amp: Float,
    scale: Float
) {
    val path = Path()
    val steps = 56
    for (i in 0..steps) {
        val a = (i.toFloat() / steps) * (2f * PI.toFloat())
        val n = sin(a * lobes + t + phaseOffset) * 0.55f +
            cos(a * (lobes + 2) - t * 1.3f + phaseOffset) * 0.45f
        val r = baseR + n * amp * scale
        val x = cx + cos(a) * r
        val y = cy + sin(a) * r
        if (i == 0) path.moveTo(x, y) else path.lineTo(x, y)
    }
    path.close()
    drawPath(
        path = path,
        brush = Brush.radialGradient(
            0f to color.copy(alpha = 0.92f),
            0.65f to color.copy(alpha = 0.42f),
            1f to Color.Transparent,
            center = Offset(cx - 10f * scale, cy - 10f * scale),
            radius = baseR + 18f * scale
        ),
        blendMode = BlendMode.Screen
    )
}
