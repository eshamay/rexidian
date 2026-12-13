#include "rexidian_shim.h"

#include <errno.h>
#include <fcntl.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#include <zlib.h>

int rx_shm_write(const char *name, const void *data, size_t len) {
    shm_unlink(name);
    int fd = shm_open(name, O_CREAT | O_RDWR | O_EXCL, 0600);
    if (fd < 0) return errno;
    if (ftruncate(fd, (off_t)len) != 0) {
        int e = errno;
        close(fd);
        shm_unlink(name);
        return e;
    }
    void *p = mmap(NULL, len, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
    if (p == MAP_FAILED) {
        int e = errno;
        close(fd);
        shm_unlink(name);
        return e;
    }
    memcpy(p, data, len);
    munmap(p, len);
    close(fd);
    return 0;
}

int rx_shm_unlink(const char *name) {
    return shm_unlink(name) == 0 ? 0 : errno;
}

static void put32(uint8_t *p, uint32_t v) {
    p[0] = (uint8_t)(v >> 24);
    p[1] = (uint8_t)(v >> 16);
    p[2] = (uint8_t)(v >> 8);
    p[3] = (uint8_t)v;
}

/* Write one PNG chunk at out[*pos]: length, type, data, CRC of type + data. */
static void chunk(uint8_t *out, size_t *pos, const char *type, const uint8_t *data, uint32_t len) {
    put32(out + *pos, len);
    memcpy(out + *pos + 4, type, 4);
    if (len) memcpy(out + *pos + 8, data, len);
    uLong crc = crc32(0L, out + *pos + 4, len + 4);
    put32(out + *pos + 8 + len, (uint32_t)crc);
    *pos += 12 + len;
}

size_t rx_png_encode(const uint8_t *rgba, int w, int h, int level, uint8_t **out) {
    if (w <= 0 || h <= 0 || !rgba || !out) return 0;
    size_t row = (size_t)w * 4;
    size_t rawLen = (row + 1) * (size_t)h;
    uint8_t *raw = malloc(rawLen);
    if (!raw) return 0;
    for (int y = 0; y < h; y++) {
        raw[(size_t)y * (row + 1)] = 0; /* filter type: none */
        memcpy(raw + (size_t)y * (row + 1) + 1, rgba + (size_t)y * row, row);
    }
    uLongf zLen = compressBound(rawLen);
    uint8_t *z = malloc(zLen);
    if (!z) {
        free(raw);
        return 0;
    }
    if (compress2(z, &zLen, raw, rawLen, level) != Z_OK) {
        free(raw);
        free(z);
        return 0;
    }
    free(raw);

    size_t total = 8 + (12 + 13) + (12 + zLen) + 12;
    uint8_t *png = malloc(total);
    if (!png) {
        free(z);
        return 0;
    }
    static const uint8_t sig[8] = {0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n'};
    memcpy(png, sig, 8);
    size_t pos = 8;
    uint8_t ihdr[13];
    put32(ihdr, (uint32_t)w);
    put32(ihdr + 4, (uint32_t)h);
    ihdr[8] = 8;  /* bit depth */
    ihdr[9] = 6;  /* color type: RGBA */
    ihdr[10] = 0; /* compression */
    ihdr[11] = 0; /* filter method */
    ihdr[12] = 0; /* no interlace */
    chunk(png, &pos, "IHDR", ihdr, 13);
    chunk(png, &pos, "IDAT", z, (uint32_t)zLen);
    chunk(png, &pos, "IEND", NULL, 0);
    free(z);
    *out = png;
    return pos;
}
