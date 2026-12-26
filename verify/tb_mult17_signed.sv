// SPDX-License-Identifier: Apache-2.0
//
// The signed 17x17 multiplier (sign correction around the 16x16 kernel) against $signed(a) * $signed(b):
// every pair of 256 corner values, then random pairs.
// verify/run.sh runs it.

module tb_mult17_signed;
  localparam int unsigned NumRandom = 2_000_000;

  logic [16:0] a, b;
  logic [33:0] p;
  longint      pairs, wrong;
  logic [16:0] corner [256];

  cve2_mult17_signed i_dut (.a, .b, .p);

  task automatic check(input logic [16:0] x, input logic [16:0] y);
    logic signed [33:0] want;
    a = x;
    b = y;
    #1;
    want = 34'($signed(x)) * 34'($signed(y));
    pairs++;
    if (p !== want) begin
      wrong++;
      if (wrong < 10) $display("wrong: %0d * %0d = %0d, got %0d", $signed(x), $signed(y), want, $signed(p));
    end
  endtask

  initial begin
    // 128 values around each power of two and around zero, in both signs
    for (int i = 0; i < 128; i++) begin
      corner[i]       = 17'((1 << (i / 8)) + (i % 8) - 4);
      corner[128 + i] = -corner[i];
    end
    for (int i = 0; i < 256; i++) for (int j = 0; j < 256; j++) check(corner[i], corner[j]);
    for (int unsigned i = 0; i < NumRandom; i++) check(17'($urandom), 17'($urandom));
    $display("%0d input pairs, %0d wrong", pairs, wrong);
    if (wrong != 0) $fatal(1, "multiplier is wrong");
    $finish;
  end
endmodule
