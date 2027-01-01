#include "SymbolFallbackPlan.h"

#include <math.h>

bool OMKSymbolSample(OMKSymbolEffectPlan plan, double elapsed,
                     OMKSymbolEffectFrame *frame) {
    if (!frame || !isfinite(elapsed) || elapsed < 0.0 ||
        !isfinite(plan.speed) || plan.speed < 0.1 || plan.speed > 8.0) {
        return false;
    }

    double baseDuration;
    switch (plan.kind) {
        case OMKSymbolPulse:
            baseDuration = 0.7;
            break;
        case OMKSymbolBounce:
            baseDuration = 0.5;
            break;
        case OMKSymbolReplace:
            if (plan.cycles != 1) {
                return false;
            }
            baseDuration = 0.25;
            break;
        default:
            return false;
    }

    double duration = baseDuration / plan.speed;
    OMKSymbolEffectFrame result = {1.0, 1.0, 0.0, false};
    if (plan.reduceMotion || (plan.cycles != 0 && elapsed >= duration * plan.cycles)) {
        result.finished = true;
        *frame = result;
        return true;
    }

    // Smooth, periodic whole-image animations. No claim is made about
    // Apple's animation curves, per-layer scheduling or symbol shape morphing.
    if (plan.kind == OMKSymbolReplace) {
        double phase = elapsed / duration;
        double progress = phase * phase * (3.0 - 2.0 * phase);
        result.opacity = progress;
        result.previousOpacity = 1.0 - progress;
    } else {
        double phase = fmod(elapsed, duration) / duration;
        double wave = sin(3.14159265358979323846 * phase);
        double envelope = wave * wave;
        if (plan.kind == OMKSymbolPulse) {
            result.opacity = 1.0 - 0.55 * envelope;
        } else {
            result.scale = 1.0 + 0.20 * envelope;
        }
    }
    *frame = result;
    return true;
}
