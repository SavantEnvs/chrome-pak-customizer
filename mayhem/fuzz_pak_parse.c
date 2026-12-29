// Fuzzes the pak reader API on an in-memory .pak: pakCheckFormat (header + entry table
// validation), pakGetFiles (all entries) and pakGetFile (id lookup incl. the v5 alias table).
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include "pak_file.h"
#include "pak_header.h"

int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
    // Same buffer shape as main.c's readFile(): calloc(size + 1). Sizes the format can't even hold
    // a version in are rejected; pakCheckFormat(buffer, size) is the library's own gate.
    if (size < 4)
        return -1;
    uint8_t *buf = calloc(size + 1, 1);
    if (buf == NULL)
        return 0;
    memcpy(buf, data, size);
    if (!pakCheckFormat(buf, (unsigned int)size)) {
        free(buf);
        return -1;
    }
    PakFile *files = pakGetFiles(buf);
    free(files);
    // look up a few ids: ones taken from the input, plus 0 and 1
    uint16_t ids[6] = {0, 1};
    for (size_t i = 0; i < 4; i++) {
        size_t o = i * 2;
        ids[2 + i] = (o + 1 < size) ? (uint16_t)(data[o] | (data[o + 1] << 8)) : 0;
    }
    for (int i = 0; i < 6; i++) {
        PakFile f = pakGetFile(buf, ids[i]);
        if (f.buffer != NULL && f.size > 0 && f.size < size)
            (void)*(volatile uint8_t *)f.buffer;
    }
    free(buf);
    return 0;
}
