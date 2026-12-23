#ifndef STORAGE_TEST_SHIMS_H
#define STORAGE_TEST_SHIMS_H

#include <stddef.h>
#include <stdint.h>

struct storage_samples {
    uint32_t count;
    uint32_t scale;
    uint16_t values[];
};

struct storage_padded {
    uint64_t identifier;
    uint8_t length;
    uint8_t bytes[];
};

size_t storage_samples_offset(void);
size_t storage_padded_offset(void);
void storage_samples_set_head(void *memory, uint32_t count, uint32_t scale);
void storage_samples_set_value(void *memory, uint32_t index, uint16_t value);
uint32_t storage_samples_scale(const void *memory);
uint16_t storage_samples_value(const void *memory, uint32_t index);

#endif
