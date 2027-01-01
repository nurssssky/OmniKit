#include "SymbolFallbackPlan.h"

#include <assert.h>
#include <math.h>
#include <stdio.h>

static bool near(double a, double b) {
    return fabs(a - b) < 1e-9;
}

static OMKSymbolEffectFrame sample(OMKSymbolEffectKind kind,
                                   double speed, unsigned cycles,
                                   bool reduceMotion, double elapsed) {
    OMKSymbolEffectFrame result;
    assert(OMKSymbolSample((OMKSymbolEffectPlan){kind, speed, cycles, reduceMotion},
                           elapsed, &result));
    return result;
}

static void assertRest(OMKSymbolEffectFrame frame, bool finished) {
    assert(near(frame.opacity, 1.0));
    assert(near(frame.scale, 1.0));
    assert(near(frame.previousOpacity, 0.0));
    assert(frame.finished == finished);
}

int main(void) {
    // Pulse actually changes alpha and returns to a stable state.
    assertRest(sample(OMKSymbolPulse, 1, 1, false, 0), false);
    OMKSymbolEffectFrame pulse = sample(OMKSymbolPulse, 1, 1, false, 0.35);
    assert(near(pulse.opacity, 0.45) && near(pulse.scale, 1) && !pulse.finished);
    assertRest(sample(OMKSymbolPulse, 1, 1, false, 0.7), true);

    // Bounce changes whole-image scale without altering opacity.
    assertRest(sample(OMKSymbolBounce, 1, 1, false, 0), false);
    OMKSymbolEffectFrame bounce = sample(OMKSymbolBounce, 1, 1, false, 0.25);
    assert(near(bounce.scale, 1.2) && near(bounce.opacity, 1) && !bounce.finished);
    assertRest(sample(OMKSymbolBounce, 1, 1, false, 0.5), true);

    // Speed and repeat policies share the same phase and finish cleanly.
    assert(near(sample(OMKSymbolPulse, 2, 1, false, 0.175).opacity, pulse.opacity));
    assert(near(sample(OMKSymbolPulse, 1, 2, false, 1.05).opacity, pulse.opacity));
    assertRest(sample(OMKSymbolPulse, 1, 2, false, 1.4), true);
    assertRest(sample(OMKSymbolBounce, 1, 0, false, 10.0), false);
    assert(near(sample(OMKSymbolBounce, 1, 0, false, 10.25).scale, bounce.scale));

    // Replacement uses a genuine complementary crossfade.
    OMKSymbolEffectFrame start = sample(OMKSymbolReplace, 1, 1, false, 0);
    assert(near(start.opacity, 0) && near(start.previousOpacity, 1));
    OMKSymbolEffectFrame middle = sample(OMKSymbolReplace, 1, 1, false, 0.125);
    assert(near(middle.opacity, 0.5) && near(middle.previousOpacity, 0.5));
    assertRest(sample(OMKSymbolReplace, 1, 1, false, 0.25), true);
    assertRest(sample(OMKSymbolReplace, 2, 1, false, 0.125), true);

    // Reduce Motion never leaves an outgoing icon or an active loop.
    assertRest(sample(OMKSymbolPulse, 1, 0, true, 0), true);
    assertRest(sample(OMKSymbolBounce, 1, 2, true, 0.1), true);
    assertRest(sample(OMKSymbolReplace, 1, 1, true, 0), true);

    // Bounds, finite values and complementary crossfade over a dense grid.
    for (unsigned i = 0; i <= 800; ++i) {
        double t = (double)i / 1000;
        OMKSymbolEffectFrame a = sample(OMKSymbolPulse, 0.5, 0, false, t);
        OMKSymbolEffectFrame b = sample(OMKSymbolBounce, 2, 0, false, t);
        OMKSymbolEffectFrame c = sample(OMKSymbolReplace, 1, 1, false, t);
        assert(a.opacity >= 0.45 - 1e-9 && a.opacity <= 1.0);
        assert(b.scale >= 1.0 && b.scale <= 1.2 + 1e-9);
        assert(c.opacity >= 0.0 && c.opacity <= 1.0);
        assert(near(c.opacity + c.previousOpacity, 1.0));
    }

    // Invalid inputs fail without writing a partial output.
    OMKSymbolEffectFrame unchanged = {42, 42, 42, true};
    OMKSymbolEffectPlan valid = {OMKSymbolPulse, 1, 1, false};
    assert(!OMKSymbolSample(valid, -1, &unchanged));
    assert(!OMKSymbolSample(valid, NAN, &unchanged));
    assert(!OMKSymbolSample(valid, INFINITY, &unchanged));
    assert(!OMKSymbolSample(valid, 0, NULL));
    OMKSymbolEffectPlan invalid[] = {
        {OMKSymbolPulse, NAN, 1, false},
        {OMKSymbolBounce, 0, 1, false},
        {OMKSymbolBounce, 9, 1, false},
        {OMKSymbolReplace, 1, 0, false},
        {OMKSymbolReplace, 1, 2, false},
        {(OMKSymbolEffectKind)99, 1, 1, false},
    };
    for (unsigned i = 0; i < sizeof(invalid) / sizeof(invalid[0]); ++i) {
        assert(!OMKSymbolSample(invalid[i], 0, &unchanged));
        assert(near(unchanged.opacity, 42) && near(unchanged.scale, 42));
        assert(near(unchanged.previousOpacity, 42) && unchanged.finished);
    }
    puts("PASS: opacity, scale, speed, repeat, replace, Reduce Motion, bounds and invalid inputs");
    return 0;
}
