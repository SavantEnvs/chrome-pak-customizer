// Fuzzes the pak_index.ini parser behind `pak -p`: pakPack (sscanf/strstr index parsing, alias
// parsing, readFile of the listed files, pakPackFiles).
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "pak_pack.h"

static char dirPath[4096]; // with trailing '/', like main.c's filesPath

static void put(const char *name, const char *content) {
    char p[4200];
    snprintf(p, sizeof p, "%s%s", dirPath, name);
    FILE *f = fopen(p, "wb");
    if (f == NULL)
        abort();
    fwrite(content, 1, strlen(content), f);
    fclose(f);
}

int LLVMFuzzerInitialize(int *argc, char ***argv) {
    (void)argc;
    (void)argv;
    const char *tmp = getenv("TMPDIR");
    snprintf(dirPath, sizeof dirPath, "%s/pakpack-XXXXXX", tmp ? tmp : "/tmp");
    if (mkdtemp(dirPath) == NULL)
        abort();
    strcat(dirPath, "/");
    put("1.bin", "hello");
    put("2.html", "<html>hi</html>");
    put("3.bin", "");
    return 0;
}

int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
    // readFile()-shaped, NUL-terminated index buffer
    char *buf = calloc(size + 1, 1);
    if (buf == NULL)
        return 0;
    memcpy(buf, data, size);
    PakFile index;
    index.id = 0;
    index.size = (uint32_t)size;
    index.buffer = buf;
    PakFile out = pakPack(index, dirPath);
    if (out.buffer != NULL)
        free(out.buffer);
    free(buf);
    return 0;
}
