// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0
//
// Integrated functional test for the VLSIFFRA-based arithmetic units.
// Exercises hardware MUL/MULH/MULHU/MULHSU, DIV/DIVU/REM/REMU (incl. the
// RISC-V special cases that stress the divider FSM, which shares the replaced
// ALU adder) and add/sub carry behaviour.
//
// Build with the M extension so real hardware instructions are emitted:
//   make RISCV_MARCH=rv32im_zicsr
// Returns 0 on success; a nonzero check id (reported by the TB as the EOC
// "FAIL return code") on the first mismatch.

#include "util.h"

// Force the RISC-V div/rem instructions directly (avoids C UB on /0 and
// INT_MIN/-1, and guarantees the hardware divider — not a constant — is used).
static inline int32_t hw_div(int32_t a, int32_t b) {
    int32_t q; asm volatile("div %0, %1, %2" : "=r"(q) : "r"(a), "r"(b)); return q;
}
static inline int32_t hw_rem(int32_t a, int32_t b) {
    int32_t r; asm volatile("rem %0, %1, %2" : "=r"(r) : "r"(a), "r"(b)); return r;
}
static inline uint32_t hw_divu(uint32_t a, uint32_t b) {
    uint32_t q; asm volatile("divu %0, %1, %2" : "=r"(q) : "r"(a), "r"(b)); return q;
}
static inline uint32_t hw_remu(uint32_t a, uint32_t b) {
    uint32_t r; asm volatile("remu %0, %1, %2" : "=r"(r) : "r"(a), "r"(b)); return r;
}

int main() {
    // ---- MUL (low 32 bits) ----
    volatile int32_t a = -12345, b = 6789;
    CHECK_ASSERT(1, (a * b) == (int32_t)(-12345 * 6789));      // -83810205
    volatile uint32_t ua = 0x0001FFFFu, ub = 0x00010003u;
    CHECK_ASSERT(2, (uint32_t)(ua * ub) == (uint32_t)(0x0001FFFFu * 0x00010003u));
    volatile uint32_t big = 0xFFFFFFFFu, two = 2;
    CHECK_ASSERT(3, (uint32_t)(big * two) == 0xFFFFFFFEu);     // wraps

    // ---- MULH / MULHU / MULHSU (high 32 bits) ----
    volatile int32_t sa = -1000000, sb = 1000000;
    int32_t mulh = (int32_t)(((int64_t)sa * (int64_t)sb) >> 32);
    CHECK_ASSERT(4, mulh == (int32_t)(((int64_t)-1000000 * 1000000) >> 32));
    volatile uint32_t hua = 0xC0000000u, hub = 0x00000004u;
    uint32_t mulhu = (uint32_t)(((uint64_t)hua * (uint64_t)hub) >> 32);
    CHECK_ASSERT(5, mulhu == (uint32_t)(((uint64_t)0xC0000000u * 0x00000004u) >> 32)); // 3
    volatile int32_t msa = -2; volatile uint32_t msb = 0x80000000u;
    int32_t mulhsu = (int32_t)(((int64_t)msa * (uint64_t)msb) >> 32);
    CHECK_ASSERT(6, mulhsu == (int32_t)(((int64_t)(-2) * (uint64_t)0x80000000u) >> 32));

    // ---- DIV / REM (signed) ----
    CHECK_ASSERT(7,  hw_div(-1000003, 997) == (-1000003 / 997));
    CHECK_ASSERT(8,  hw_rem(-1000003, 997) == (-1000003 % 997));
    CHECK_ASSERT(9,  hw_div(1000003, -997) == (1000003 / -997));
    CHECK_ASSERT(10, hw_rem(1000003, -997) == (1000003 % -997));

    // ---- DIVU / REMU (unsigned) ----
    CHECK_ASSERT(11, hw_divu(0xFFFFFFFFu, 7u) == (0xFFFFFFFFu / 7u));
    CHECK_ASSERT(12, hw_remu(0xFFFFFFFFu, 7u) == (0xFFFFFFFFu % 7u));

    // ---- RISC-V divide special cases (stress divider FSM + shared ALU adder) ----
    CHECK_ASSERT(13, hw_div(1234, 0) == -1);                         // x/0 = -1
    CHECK_ASSERT(14, hw_rem(1234, 0) == 1234);                       // x%0 = x
    CHECK_ASSERT(15, hw_divu(1234u, 0u) == 0xFFFFFFFFu);             // x/0 = all ones
    CHECK_ASSERT(16, hw_remu(1234u, 0u) == 1234u);                   // x%0 = x
    CHECK_ASSERT(17, hw_div((int32_t)0x80000000, -1) == (int32_t)0x80000000); // overflow -> x
    CHECK_ASSERT(18, hw_rem((int32_t)0x80000000, -1) == 0);          // overflow rem -> 0

    // ---- ADD/SUB carry/overflow (exercises the VLSIFFRA ALU adder) ----
    volatile uint32_t c0 = 0xFFFFFFFFu, c1 = 1;
    CHECK_ASSERT(19, (uint32_t)(c0 + c1) == 0u);                     // carry out, wraps
    volatile int32_t o0 = 2000000000, o1 = 2000000000;
    CHECK_ASSERT(20, (uint32_t)(o0 + o1) == 4000000000u);           // signed overflow value
    CHECK_ASSERT(21, (uint32_t)(0 - c1) == 0xFFFFFFFFu);            // borrow

    return 0;
}
