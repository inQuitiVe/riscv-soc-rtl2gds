// Copyright 2024 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51
//
// Authors:
// - Philippe Sauter <phsauter@iis.ee.ethz.ch>

module croc_chip import croc_pkg::*; #(
  parameter int unsigned GpioCount = croc_pkg::ChipGpioCount
) (
  input  wire clk_i,
  input  wire rst_ni,
  input  wire ref_clk_i,

  input  wire jtag_tck_i,
  input  wire jtag_trst_ni,
  input  wire jtag_tms_i,
  input  wire jtag_tdi_i,
  output wire jtag_tdo_o,

  input  wire uart_rx_i,
  output wire uart_tx_o,

  input  wire testmode_i,
  output wire status_o,

  inout  wire [GpioCount-1:0] gpio_io,
  output wire unused0_o,
  output wire unused1_o,
  output wire unused2_o,
  output wire unused3_o,

  inout wire VDD,
  inout wire VSS,
  inout wire VDDIO,
  inout wire VSSIO
);
    logic soc_clk_i;
    logic soc_rst_ni;
    logic soc_ref_clk_i;
    logic soc_testmode_i;

    logic soc_jtag_tck_i;
    logic soc_jtag_trst_ni;
    logic soc_jtag_tms_i;
    logic soc_jtag_tdi_i;
    logic soc_jtag_tdo_o;

    logic soc_status_o;

    logic [GpioCount-1:0] soc_gpio_i;
    logic [GpioCount-1:0] soc_gpio_o;
    logic [GpioCount-1:0] soc_gpio_out_en_o;

    sg13g2_IOPadIn        pad_clk_i        (.pad(clk_i),        .p2c(soc_clk_i));
    sg13g2_IOPadIn        pad_rst_ni       (.pad(rst_ni),       .p2c(soc_rst_ni));
    sg13g2_IOPadIn        pad_ref_clk_i    (.pad(ref_clk_i),    .p2c(soc_ref_clk_i));
    sg13g2_IOPadIn        pad_jtag_tck_i   (.pad(jtag_tck_i),   .p2c(soc_jtag_tck_i));
    sg13g2_IOPadIn        pad_jtag_trst_ni (.pad(jtag_trst_ni), .p2c(soc_jtag_trst_ni));
    sg13g2_IOPadIn        pad_jtag_tms_i   (.pad(jtag_tms_i),   .p2c(soc_jtag_tms_i));
    sg13g2_IOPadIn        pad_jtag_tdi_i   (.pad(jtag_tdi_i),   .p2c(soc_jtag_tdi_i));
    sg13g2_IOPadOut16mA   pad_jtag_tdo_o   (.pad(jtag_tdo_o),   .c2p(soc_jtag_tdo_o));

    sg13g2_IOPadIn        pad_uart_rx_i    (.pad(uart_rx_i),  .p2c(soc_uart_rx_i));
    sg13g2_IOPadOut16mA   pad_uart_tx_o    (.pad(uart_tx_o),  .c2p(soc_uart_tx_o));

    sg13g2_IOPadIn        pad_testmode_i   (.pad(testmode_i), .p2c(soc_testmode_i));
    sg13g2_IOPadOut16mA   pad_status_o     (.pad(status_o),   .c2p(soc_status_o));

    for (genvar i = 0; i < GpioCount; i++) begin : gen_gpio_pad
      sg13g2_IOPadInOut30mA pad_gpio_io (
        .pad    ( gpio_io[i]              ),
        .c2p    ( soc_gpio_o[i]           ),
        .p2c    ( soc_gpio_i[i]           ),
        .c2p_en ( soc_gpio_out_en_o[i]    )
      );
    end
    sg13g2_IOPadOut16mA   pad_unused0_o    (.pad(unused0_o), .c2p(soc_status_o));
    sg13g2_IOPadOut16mA   pad_unused1_o    (.pad(unused1_o), .c2p(soc_status_o));
    sg13g2_IOPadOut16mA   pad_unused2_o    (.pad(unused2_o), .c2p(soc_status_o));
    sg13g2_IOPadOut16mA   pad_unused3_o    (.pad(unused3_o), .c2p(soc_status_o));

    (* dont_touch = "true" *)sg13g2_IOPadVdd pad_vdd0();
    (* dont_touch = "true" *)sg13g2_IOPadVdd pad_vdd1();
    (* dont_touch = "true" *)sg13g2_IOPadVdd pad_vdd2();
    (* dont_touch = "true" *)sg13g2_IOPadVdd pad_vdd3();

    (* dont_touch = "true" *)sg13g2_IOPadVss pad_vss0();
    (* dont_touch = "true" *)sg13g2_IOPadVss pad_vss1();
    (* dont_touch = "true" *)sg13g2_IOPadVss pad_vss2();
    (* dont_touch = "true" *)sg13g2_IOPadVss pad_vss3();

    (* dont_touch = "true" *)sg13g2_IOPadIOVdd pad_vddio0();
    (* dont_touch = "true" *)sg13g2_IOPadIOVdd pad_vddio1();
    (* dont_touch = "true" *)sg13g2_IOPadIOVdd pad_vddio2();
    (* dont_touch = "true" *)sg13g2_IOPadIOVdd pad_vddio3();

    (* dont_touch = "true" *)sg13g2_IOPadIOVss pad_vssio0();
    (* dont_touch = "true" *)sg13g2_IOPadIOVss pad_vssio1();
    (* dont_touch = "true" *)sg13g2_IOPadIOVss pad_vssio2();
    (* dont_touch = "true" *)sg13g2_IOPadIOVss pad_vssio3();

    // The 24 pad sites that 8 instead of 32 GPIOs leave free carry extra supply pads.
    // The design-space sweeps leave them out, so that they measure the GPIO pads alone.
`ifndef CUSTOM_NO_EXTRA_SUPPLY_PADS
    (* dont_touch = "true" *)sg13g2_IOPadVdd pad_vdd4();
    (* dont_touch = "true" *)sg13g2_IOPadVdd pad_vdd5();
    (* dont_touch = "true" *)sg13g2_IOPadVdd pad_vdd6();
    (* dont_touch = "true" *)sg13g2_IOPadVdd pad_vdd7();
    (* dont_touch = "true" *)sg13g2_IOPadVdd pad_vdd8();
    (* dont_touch = "true" *)sg13g2_IOPadVdd pad_vdd9();
    (* dont_touch = "true" *)sg13g2_IOPadVss pad_vss4();
    (* dont_touch = "true" *)sg13g2_IOPadVss pad_vss5();
    (* dont_touch = "true" *)sg13g2_IOPadVss pad_vss6();
    (* dont_touch = "true" *)sg13g2_IOPadVss pad_vss7();
    (* dont_touch = "true" *)sg13g2_IOPadVss pad_vss8();
    (* dont_touch = "true" *)sg13g2_IOPadVss pad_vss9();
    (* dont_touch = "true" *)sg13g2_IOPadIOVdd pad_vddio4();
    (* dont_touch = "true" *)sg13g2_IOPadIOVdd pad_vddio5();
    (* dont_touch = "true" *)sg13g2_IOPadIOVdd pad_vddio6();
    (* dont_touch = "true" *)sg13g2_IOPadIOVdd pad_vddio7();
    (* dont_touch = "true" *)sg13g2_IOPadIOVdd pad_vddio8();
    (* dont_touch = "true" *)sg13g2_IOPadIOVdd pad_vddio9();
    (* dont_touch = "true" *)sg13g2_IOPadIOVss pad_vssio4();
    (* dont_touch = "true" *)sg13g2_IOPadIOVss pad_vssio5();
    (* dont_touch = "true" *)sg13g2_IOPadIOVss pad_vssio6();
    (* dont_touch = "true" *)sg13g2_IOPadIOVss pad_vssio7();
    (* dont_touch = "true" *)sg13g2_IOPadIOVss pad_vssio8();
    (* dont_touch = "true" *)sg13g2_IOPadIOVss pad_vssio9();
`endif

  croc_soc #(
    .GpioCount  ( GpioCount            ),
    .RV32MParam ( croc_pkg::CoreRV32M  ),
    .RV32BParam ( croc_pkg::CoreRV32B  )
  )
  i_croc_soc (
    .clk_i          ( soc_clk_i      ),
    .rst_ni         ( soc_rst_ni     ),
    .ref_clk_i      ( soc_ref_clk_i  ),
    .testmode_i     ( soc_testmode_i ),
    .status_o       ( soc_status_o   ),

    .jtag_tck_i     ( soc_jtag_tck_i   ),
    .jtag_tdi_i     ( soc_jtag_tdi_i   ),
    .jtag_tdo_o     ( soc_jtag_tdo_o   ),
    .jtag_tms_i     ( soc_jtag_tms_i   ),
    .jtag_trst_ni   ( soc_jtag_trst_ni ),

    .uart_rx_i      ( soc_uart_rx_i ),
    .uart_tx_o      ( soc_uart_tx_o ),

    .gpio_i         ( soc_gpio_i        ),
    .gpio_o         ( soc_gpio_o        ),
    .gpio_out_en_o  ( soc_gpio_out_en_o )
  );

endmodule
