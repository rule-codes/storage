#include "storage_test_shims.h"

size_t storage_samples_offset(void) { return offsetof(struct storage_samples, values); }

size_t storage_padded_offset(void) { return offsetof(struct storage_padded, bytes); }

void storage_samples_set_head(void *memory, uint32_t count, uint32_t scale) {
    ((struct storage_samples *)memory)->count = count;
    ((struct storage_samples *)memory)->scale = scale;
}

void storage_samples_set_value(void *memory, uint32_t index, uint16_t value) {
    ((struct storage_samples *)memory)->values[index] = value;
}

uint32_t storage_samples_scale(const void *memory) { return ((const struct storage_samples *)memory)->scale; }

uint16_t storage_samples_value(const void *memory, uint32_t index) {
    return ((const struct storage_samples *)memory)->values[index];
}
