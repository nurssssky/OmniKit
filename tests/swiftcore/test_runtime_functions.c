#include <stdint.h>
#include <stdio.h>
#include <string.h>

typedef void *OpaqueValue;
typedef const void *Metadata;
typedef const void *WitnessTable;
typedef const void *FunctionTypeMetadata;

extern FunctionTypeMetadata __attribute__((swiftcall))
swift_getFunctionTypeMetadata(unsigned long flags, unsigned long diffKind,
                              const Metadata **parameters, const uint32_t *parameterFlags,
                              const Metadata *result);
extern FunctionTypeMetadata __attribute__((swiftcall))
swift_getExtendedFunctionTypeMetadata(unsigned long flags, unsigned long diffKind,
                                      const Metadata **parameters,
                                      const uint32_t *parameterFlags, const Metadata *result,
                                      const Metadata *globalActor, uint32_t extendedFlags,
                                      const Metadata *thrownError);
extern void __attribute__((swiftcall))
swift_willThrowTypedImpl(OpaqueValue *value, const Metadata *type,
                         const WitnessTable *errorConformance);
extern const void *__attribute__((swiftcall))
swift_getTypeByMangledNameInContext(const char *name, size_t nameLength, const void *context,
                                    const void *const *genericArgs);

extern const Metadata errTypeMetadata asm("_$s5RfErr1EON");
extern const WitnessTable errErrorConformance asm("_$s5RfErr1EOs5ErrorAAMc");

static const void *lookup(const char *name) {
    return swift_getTypeByMangledNameInContext(name, strlen(name), NULL, NULL);
}

int main(void) {
    const Metadata *intMeta = lookup("Si");
    const Metadata *voidMeta = lookup("yt");
    const Metadata *mainActorMeta = lookup("ScM");
    if (!intMeta || !voidMeta || !mainActorMeta) {
        fprintf(stderr, "FAIL: missing metadata lookup\n");
        return 1;
    }
    const Metadata *params[2] = { intMeta, intMeta };
    uint32_t pflags[2] = { 0, 0 };
    FunctionTypeMetadata plain = swift_getFunctionTypeMetadata(0, 0, params, pflags, voidMeta);
    FunctionTypeMetadata extPlain = swift_getExtendedFunctionTypeMetadata(
        0, 0, params, pflags, voidMeta, NULL, 0, NULL);
    if (!plain || extPlain != plain) {
        fprintf(stderr, "FAIL: plain=%p ext=%p\n", plain, extPlain);
        return 1;
    }
    FunctionTypeMetadata extActor = swift_getExtendedFunctionTypeMetadata(
        0, 0, params, pflags, voidMeta, mainActorMeta, 0, NULL);
    if (!extActor || (*(const uint64_t *)extActor & 0xff) != 0x02) {
        fprintf(stderr, "FAIL: actor=%p\n", extActor);
        return 1;
    }
    _Alignas(8) uint8_t value[8] = { 0 };
    swift_willThrowTypedImpl((OpaqueValue *)value, &errTypeMetadata, &errErrorConformance);
    printf("RUNTIME_FUNCTIONS_PASS plain=eq actor_kind=0x2 will_throw=ok\n");
    return 0;
}
