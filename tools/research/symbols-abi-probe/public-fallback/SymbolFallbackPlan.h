#ifndef OMK_SYMBOL_FALLBACK_PLAN_H
#define OMK_SYMBOL_FALLBACK_PLAN_H

#include <stdbool.h>

// Owned-client effects, unrelated to the Symbols ABI. The two images of a
// replacement overlap; other effects operate on the current image only.
typedef enum {
    OMKSymbolPulse,
    OMKSymbolBounce,
    OMKSymbolReplace
} OMKSymbolEffectKind;

typedef struct {
    OMKSymbolEffectKind kind;
    double speed;            // 0.1 ... 8.0, local fallback policy
    unsigned int cycles;     // zero = continuous; replacement permits one cycle
    bool reduceMotion;
} OMKSymbolEffectPlan;

typedef struct {
    double opacity;          // current image
    double scale;
    double previousOpacity;  // outgoing image, for replacement only
    bool finished;
} OMKSymbolEffectFrame;

// Pure sampling function. Returns false without modifying *frame for invalid
// input. Time is elapsed seconds; sample zero is the first visible frame.
bool OMKSymbolSample(OMKSymbolEffectPlan plan, double elapsed,
                     OMKSymbolEffectFrame *frame);

#endif
