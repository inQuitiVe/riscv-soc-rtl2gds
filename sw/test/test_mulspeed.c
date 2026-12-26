// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0
//
// Cycles of an 8 x 8 matrix product with signed 8-bit entries, to compare the multipliers of the core (CUSTOM_RV32M).
// Without the M extension (make RISCV_MARCH=rv32i_zicsr) the compiler calls a software multiply.
// Prints the cycle count and returns 0 when the product is right.

#include "print.h"
#include "uart.h"
#include "util.h"

#define N 8
static int32_t a[N][N], b[N][N], c[N][N];

static __attribute__((noinline)) void product(void) {
    for (int i = 0; i < N; i++)
        for (int j = 0; j < N; j++) {
            int32_t sum = 0;
            for (int k = 0; k < N; k++) sum += a[i][k] * b[k][j];
            c[i][j] = sum;
        }
}

// Shift-and-add product of two signed 8-bit values: checks the result without the multiplier.
static int32_t slow_mul(int32_t x, int32_t y) {
    int32_t r = 0;
    for (int bit = 0; bit < 8; bit++)
        if ((y >> bit) & 1) r += (bit == 7) ? -(x << 7) : (x << bit);
    return r;
}

int main() {
    uart_init();
    uint32_t seed = 0x2545F491;
    for (int i = 0; i < N; i++)
        for (int j = 0; j < N; j++) {  // xorshift: signed 8-bit entries
            seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5;
            a[i][j] = (int8_t)seed;
            b[i][j] = (int8_t)(seed >> 8);
        }
    uint32_t start = (uint32_t)get_mcycle();
    product();
    uint32_t cycles = (uint32_t)get_mcycle() - start;
    printf("cycles 0x%x\n", cycles);
    uart_write_flush();
    for (int i = 0; i < N; i++)
        for (int j = 0; j < N; j++) {
            int32_t want = 0;
            for (int k = 0; k < N; k++) want += slow_mul(a[i][k], b[k][j]);
            CHECK_ASSERT(1, c[i][j] == want);
        }
    return 0;
}
