#include <stdint.h>

typedef struct {
    uintptr_t identity;
    uintptr_t implementation;
} OmniKitExecutorRef;

extern void swift_job_run(void *job, OmniKitExecutorRef executor);

void swift_job_run_on_task_executor(void *job, OmniKitExecutorRef taskExecutor) {
    swift_job_run(job, taskExecutor);
}
