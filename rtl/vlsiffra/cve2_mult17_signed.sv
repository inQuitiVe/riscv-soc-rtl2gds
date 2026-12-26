// Copyright (c) 2025
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0
//
// Signed 17x17 -> 34-bit multiplier built around the unsigned VLSIFFRA
// 16x16 Booth/Dadda kernel (vlsiffra_mult16u), using Baugh-Wooley sign
// correction. Drops into the CVE2 fast mult/div kernel in place of the
// inferred  $signed({sign,op})*$signed({sign,op})  expression.
//
//   A = a[15:0] - a[16]*2^16   (17-bit signed)
//   B = b[15:0] - b[16]*2^16
//   A*B = a16*b16 - 2^16*(sa*b16) - 2^16*(sb*a16) + 2^32*(sa*sb)
//
// where a16*b16 (unsigned 16x16) is produced by the VLSIFFRA kernel.

module cve2_mult17_signed (
  input  logic [16:0] a,   // 17-bit signed multiplicand
  input  logic [16:0] b,   // 17-bit signed multiplier
  output logic [33:0] p    // 34-bit signed product
);

  logic [15:0] a16, b16;
  logic        sa, sb;
  logic [31:0] up;         // unsigned 16x16 partial product (a16 * b16)

  assign a16 = a[15:0];
  assign b16 = b[15:0];
  assign sa  = a[16];
  assign sb  = b[16];

  // VLSIFFRA-generated unsigned 16x16 Booth-radix4 / Dadda multiplier.
  vlsiffra_mult16u u_kernel (
    .a (a16),
    .b (b16),
    .o (up)
  );

  // Baugh-Wooley sign correction.
  logic [33:0] base;
  logic [33:0] corr_a;
  logic [33:0] corr_b;
  logic [33:0] corr_ab;

  assign base    = {2'b00, up};                          // a16 * b16
  assign corr_a  = sa ? {2'b00, b16, 16'b0} : 34'b0;     // 2^16 * b16
  assign corr_b  = sb ? {2'b00, a16, 16'b0} : 34'b0;     // 2^16 * a16
  assign corr_ab = (sa & sb) ? (34'b1 << 32) : 34'b0;    // 2^32

  assign p = base - corr_a - corr_b + corr_ab;

endmodule
