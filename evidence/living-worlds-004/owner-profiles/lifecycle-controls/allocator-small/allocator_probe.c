#define _GNU_SOURCE
#include <limits.h>
#include <malloc.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

static char output_directory[PATH_MAX];
static double wall_time(void) {
    struct timespec t;
    clock_gettime(CLOCK_REALTIME, &t);
    return (double)t.tv_sec + (double)t.tv_nsec / 1000000000.0;
}
static void snapshot_xml(const char *name) {
    char path[PATH_MAX];
    if (snprintf(path, sizeof(path), "%s/%s", output_directory, name) >= (int)sizeof(path)) return;
    FILE *f = fopen(path, "w");
    if (f) { malloc_info(0, f); fclose(f); }
}
static void write_counts(FILE *f, const struct mallinfo2 *m) {
    fprintf(f, "{\"arena_bytes\":%zu,\"used_arena_bytes\":%zu,\"free_arena_bytes\":%zu,\"mmap_bytes\":%zu,\"mmap_regions\":%zu,\"free_chunks\":%zu,\"fastbin_free_bytes\":%zu,\"top_releasable_bytes\":%zu}",
        m->arena, m->uordblks, m->fordblks, m->hblkhd, m->hblks, m->ordblks, m->fsmblks, m->keepcost);
}
static void *observe_then_trim(void *unused) {
    (void)unused;
    char request[PATH_MAX], result[PATH_MAX], staging[PATH_MAX];
    if (snprintf(request, sizeof(request), "%s/allocator-trim.request", output_directory) >= (int)sizeof(request) ||
        snprintf(result, sizeof(result), "%s/allocator-result.json", output_directory) >= (int)sizeof(result) ||
        snprintf(staging, sizeof(staging), "%s/allocator-result.pending", output_directory) >= (int)sizeof(staging)) return NULL;
    while (access(request, F_OK) != 0) usleep(20000);
    snapshot_xml("malloc-before.xml");
    struct mallinfo2 before = mallinfo2();
    double started = wall_time();
    int requested = getenv("XENO_ALLOCATOR_MODE") == NULL || strcmp(getenv("XENO_ALLOCATOR_MODE"), "observe") != 0;
    int released = requested ? malloc_trim(0) : -1;
    double finished = wall_time();
    struct mallinfo2 after = mallinfo2();
    snapshot_xml("malloc-after.xml");
    FILE *f = fopen(staging, "w");
    if (f) {
        fprintf(f, "{\"schema\":\"xenovection.allocator-diagnostic.v1\",\"intervention\":\"Process-only matched snapshot/trim diagnostic after Main release; trim_return -1 denotes the no-op control; never installed in production\",\"started_unix\":%.9f,\"finished_unix\":%.9f,\"trim_return\":%d,\"before\":", started, finished, released);
        write_counts(f, &before);
        fprintf(f, ",\"after\":");
        write_counts(f, &after);
        fprintf(f, "}\n");
        fclose(f);
        rename(staging, result);
    }
    return NULL;
}
__attribute__((constructor)) static void start_probe(void) {
    const char *directory = getenv("XENO_ALLOCATOR_PROBE_DIR");
    if (!directory || strlen(directory) >= sizeof(output_directory)) return;
    strcpy(output_directory, directory);
    pthread_t worker;
    if (pthread_create(&worker, NULL, observe_then_trim, NULL) == 0) pthread_detach(worker);
}
