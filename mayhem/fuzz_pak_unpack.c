// Fuzzes the full unpack path of `pak -u`: pakCheckFormat then pakUnpack (entry extraction,
// file-type sniffing, pak_index.ini generation, file writes) on an in-memory .pak.
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "pak_pack.h"
#include "pak_header.h"

static char outDir[4096];

int LLVMFuzzerInitialize(int *argc, char ***argv) {
    (void)argc;
    (void)argv;
    const char *tmp = getenv("TMPDIR");
    snprintf(outDir, sizeof outDir, "%s/pakunpack-XXXXXX", tmp ? tmp : "/tmp");
    if (mkdtemp(outDir) == NULL)
        abort();
    return 0;
}

int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
    if (size < 4)
        return -1;
    // readFile()-shaped buffer: calloc(size + 1)
    uint8_t *buf = calloc(size + 1, 1);
    if (buf == NULL)
        return 0;
    memcpy(buf, data, size);
    // main.c's pakUnpackPath: pakCheckFormat gates pakUnpack.
    // Output goes to a per-process scratch dir; files are only written, never read back, so an
    // input's result does not depend on earlier inputs.
    if (!pakCheckFormat(buf, (unsigned int)size)) {
        free(buf);
        return -1;
    }
    pakUnpack(buf, outDir);
    free(buf);
    return 0;
}
