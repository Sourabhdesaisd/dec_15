// -----------------------------------------------------------------------------
// USB 2.0 PHY top-level checker, attached with SystemVerilog bind.
//
// This checker observes the actual phy_top ports plus selected internal
// verification points. It does not drive or modify the DUT.
//
// The existing usb_scoreboard + usb_wire_decoder remain responsible for the
// complete SIE-byte-to-USB-wire decode/compare (SYNC, NRZI, bit stuffing, EOP).
// This module checks PHY interface protocol, line states, RX qualification,
// speed/power status update enables, test-mode decode and CDR path selection.
// -----------------------------------------------------------------------------

module usb_phy_bind_checker (
    input logic        clk,
    input logic        rst_n,

    // PHY speed control
    input logic [1:0]  active_speed,
    input logic        sie_clk_en,
    input logic        phy_speed,
    input logic        suspended,
    input logic        bus_idle,

    // SIE TX interface
    input logic [7:0]  sie_data,
    input logic        sie_valid,
    input logic        sie_sop,
    input logic        sie_eop,
    input logic        sie_ready,

    // TX wire outputs and internal TX status
    input logic        dp,
    input logic        dm,
    input logic        tx_valid,
    input logic        chirp_k_en,
    input logic        resume_k_en,

    // Test-mode request and decoded/latched selections
    input logic [7:0]  test_sel,
    input logic        test_mode_active,
    input logic [2:0]  test_sel_eff,
    input logic [2:0]  tx_test_mode,

    // PHY RX outputs and internal combined error
    input logic [7:0]  DataOut,
    input logic        RxValid,
    input logic        RxActive,
    input logic        RxError,
    input logic        rx_sop,
    input logic        rx_eop,
    input logic        rx_stuff_err,
    input logic        rx_align_err,
    input logic        rx_line_err,
    input logic        rx_sync_err,
    input logic        rx_bus_reset,

    // CDR top-level recovered signals and selected-path observations
    input logic        d_plus,
    input logic        d_minus,
    input logic        recovered_bit_clk,
    input logic        cdr_is_hs,
    input logic        cdr_hs_en,
    input logic        cdr_fsls_en,
    input logic        cdr_hs_strobe,
    input logic        cdr_fsls_strobe,
    input logic        cdr_hs_dp_out,
    input logic        cdr_hs_dm_out,
    input logic        cdr_fsls_dp_out,
    input logic        cdr_fsls_dm_out
);

    integer fail_count;

    // All checker failures are simulator errors so they are visible in xrun.log
    // and fail the regression's error-count check.
    task automatic checker_error(input string message);
        begin
            fail_count = fail_count + 1;
            $error("[USB_PHY_CHECKER][FAIL] %s", message);
        end
    endtask

    initial begin
        fail_count = 0;
        $display("[USB_PHY_CHECKER] Bound to phy_top. Digital PHY checks enabled.");
    end

    // -------------------------------------------------------------------------
    // 1. TX electrical-symbol sanity and idle line state.
    //
    // Line-state encoding from tx_line_state_converter / phy_tx_top:
    //   LS J = 01, FS J = 10, HS idle = SE0 = 00.
    //   SE1 = 11 is never a legal driven USB data symbol.
    // -------------------------------------------------------------------------
    always @(negedge clk) begin : TX_LINE_CHECKS
        if (rst_n === 1'b1) begin
            if ($isunknown(tx_valid)) begin
                checker_error("tx_valid is X/Z");
            end
            else if (tx_valid) begin
                if ($isunknown({dp, dm})) begin
                    checker_error("D+/D- contains X/Z while TX is active");
                end
                else if ({dp, dm} == 2'b11) begin
                    checker_error("TX drives illegal SE1 line state (D+=1,D-=1)");
                end
            end
            else begin
                case (active_speed)
                    2'b00: begin // LS idle J
                        if ({dp, dm} !== 2'b01)
                            checker_error("LS TX idle line state is not J (D+=0,D-=1)");
                    end
                    2'b01: begin // FS idle J
                        if ({dp, dm} !== 2'b10)
                            checker_error("FS TX idle line state is not J (D+=1,D-=0)");
                    end
                    2'b10: begin // HS idle SE0
                        if ({dp, dm} !== 2'b00)
                            checker_error("HS TX idle line state is not SE0 (D+=0,D-=0)");
                    end
                    default: ; // Ignore illegal/unknown speed here; speed checks belong to control tests.
                endcase
            end

            // Chirp K and remote-wakeup K are driven through the PHY TX path.
            if (chirp_k_en || resume_k_en) begin
                if (!tx_valid)
                    checker_error("chirp_k_en/resume_k_en asserted while tx_valid is low");

                case (active_speed)
                    2'b00: begin // LS K
                        if ({dp, dm} !== 2'b10)
                            checker_error("LS forced K is not D+=1,D-=0");
                    end
                    2'b01, 2'b10: begin // FS/HS K
                        if ({dp, dm} !== 2'b01)
                            checker_error("FS/HS forced K is not D+=0,D-=1");
                    end
                    default: ;
                endcase

                if (sie_ready)
                    checker_error("SIE ready is high while PHY is forcing chirp/resume K");
            end

            // Test_J and Test_K only apply in HS. The TX block's latched
            // tm_mode is used here, not the request selector, because the
            // request is accepted only when the TX path is idle.
            if ((active_speed != 2'b10) && (tx_test_mode != 3'd0))
                checker_error("HS test-mode selection is active while PHY speed is not HS");

            if (tx_test_mode == 3'd1) begin // Test_J
                if (!tx_valid)
                    checker_error("Test_J selected but tx_valid is low");
                if ({dp, dm} !== 2'b10)
                    checker_error("Test_J does not drive HS J (D+=1,D-=0)");
                if (sie_ready)
                    checker_error("SIE ready is high during Test_J");
            end
            else if (tx_test_mode == 3'd2) begin // Test_K
                if (!tx_valid)
                    checker_error("Test_K selected but tx_valid is low");
                if ({dp, dm} !== 2'b01)
                    checker_error("Test_K does not drive HS K (D+=0,D-=1)");
                if (sie_ready)
                    checker_error("SIE ready is high during Test_K");
            end
            else if (tx_test_mode == 3'd4) begin // Test_Packet
                if (sie_ready)
                    checker_error("SIE ready is high while Test_Packet generator owns TX");
            end
            // Test_SE0_NAK (selector 3) is a protocol-layer response; it does
            // not force a special PHY line state and is intentionally not
            // checked as a PHY-generated NAK here.
        end
    end

    // -------------------------------------------------------------------------
    // 2. Test selector decode.
    //
    // USB 2.0 selector values supported by this device PHY:
    // 01=J, 02=K, 03=SE0_NAK, 04=Test_Packet. All others decode to OFF.
    // -------------------------------------------------------------------------
    always @(negedge clk) begin : TEST_MODE_DECODE_CHECK
        logic [2:0] expected_sel;
        if (rst_n === 1'b1) begin
            expected_sel = 3'd0;
            if (test_mode_active) begin
                case (test_sel)
                    8'h01: expected_sel = 3'd1;
                    8'h02: expected_sel = 3'd2;
                    8'h03: expected_sel = 3'd3;
                    8'h04: expected_sel = 3'd4;
                    default: expected_sel = 3'd0;
                endcase
            end

            if (test_sel_eff !== expected_sel) begin
                checker_error($sformatf(
                    "test selector decode mismatch: active=%0b test_sel=0x%02h expected_eff=%0d actual_eff=%0d",
                    test_mode_active, test_sel, expected_sel, test_sel_eff));
            end
        end
    end

    // -------------------------------------------------------------------------
    // 3. RX protocol qualification.
    //
    // phy_rx_top specifies that RxValid bytes occur during RxActive, packet
    // SOP/EOP markers are qualified by RxValid, and RxError is high only while
    // RxActive is high (including the final active SIE clock).
    // -------------------------------------------------------------------------
    always @(negedge clk) begin : RX_QUALIFICATION_CHECKS
        if (rst_n === 1'b1) begin
            if (RxValid && !RxActive)
                checker_error("RxValid asserted while RxActive is low");

            if (rx_sop && !RxValid)
                checker_error("rx_sop asserted without RxValid");

            if (rx_eop && !RxValid)
                checker_error("rx_eop asserted without RxValid");

            if (RxError && !RxActive)
                checker_error("RxError asserted outside RxActive");

            if (RxValid && $isunknown(DataOut))
                checker_error("DataOut contains X/Z while RxValid is high");
        end
    end

    // -------------------------------------------------------------------------
    // 4. Registered SIE-visible outputs must hold when the preceding PHY
    //    clock did not have sie_clk_en asserted.
    //
    // This checks the output timing boundary, not the value of the status.
    // -------------------------------------------------------------------------
    logic        have_previous_sample;
    logic        previous_sie_clk_en;
    logic [21:0] previous_sie_outputs;
    logic [21:0] current_sie_outputs;

    always_comb begin
        current_sie_outputs = {
            DataOut,
            RxValid,
            RxActive,
            RxError,
            rx_sop,
            rx_eop,
            rx_stuff_err,
            rx_align_err,
            rx_line_err,
            rx_sync_err,
            rx_bus_reset,
            phy_speed,
            suspended,
            bus_idle
        };
    end

    always @(posedge clk or negedge rst_n) begin : SIE_OUTPUT_HOLD_CHECK
        if (!rst_n) begin
            have_previous_sample <= 1'b0;
            previous_sie_clk_en  <= 1'b1;
            previous_sie_outputs <= '0;
        end
        else begin
            if (have_previous_sample && !previous_sie_clk_en &&
                (current_sie_outputs !== previous_sie_outputs)) begin
                checker_error("SIE-visible RX/status outputs changed without a preceding sie_clk_en");
            end

            previous_sie_outputs <= current_sie_outputs;
            previous_sie_clk_en  <= sie_clk_en;
            have_previous_sample <= 1'b1;
        end
    end

    // -------------------------------------------------------------------------
    // 5. CDR path selection and output mux.
    //
    // The CDR is selected from the active internal PHY speed, not from the
    // device's maximum speed capability (usb_speed).
    // -------------------------------------------------------------------------
    always @(negedge clk) begin : CDR_PATH_CHECKS
        if (rst_n === 1'b1) begin
            if (cdr_is_hs !== (active_speed == 2'b10))
                checker_error("CDR HS select does not match active PHY speed");

            if (cdr_hs_en !== cdr_is_hs)
                checker_error("HS CDR enable does not match CDR speed selection");

            if (cdr_fsls_en !== !cdr_is_hs)
                checker_error("FS/LS CDR enable does not match CDR speed selection");

            if (recovered_bit_clk !== (cdr_is_hs ? cdr_hs_strobe : cdr_fsls_strobe))
                checker_error("recovered bit strobe does not match selected CDR path");

            if ({d_plus, d_minus} !==
                (cdr_is_hs ? {cdr_hs_dp_out, cdr_hs_dm_out} :
                             {cdr_fsls_dp_out, cdr_fsls_dm_out}))
                checker_error("recovered D+/D- do not match selected CDR path");
        end
    end

    final begin
        if (fail_count == 0)
            $display("[USB_PHY_CHECKER][PASS] No checker violations detected.");
        else
            $display("[USB_PHY_CHECKER][SUMMARY] Checker violations=%0d", fail_count);
    end

endmodule

// -----------------------------------------------------------------------------
// Bind checker to every phy_top instance.
// Compile this file after rtl/phy_top.sv.
// -----------------------------------------------------------------------------
bind phy_top usb_phy_bind_checker u_usb_phy_bind_checker (
    .clk                 (clk),
    .rst_n               (rst_n),

    .active_speed        (speed),
    .sie_clk_en          (sie_clk_en),
    .phy_speed     (phy_speed),
    .suspended           (suspended),
    .bus_idle            (bus_idle),

    .sie_data            (sie_data),
    .sie_valid           (sie_valid),
    .sie_sop             (sie_sop),
    .sie_eop             (sie_eop),
    .sie_ready           (sie_ready),

    .dp                  (dp),
    .dm                  (dm),
    .tx_valid            (tx_valid),
    .chirp_k_en          (chirp_k_en),
    .resume_k_en         (resume_k_en),

    .test_sel            (test_sel),
    .test_mode_active    (test_mode_active),
    .test_sel_eff        (test_sel_eff),
    .tx_test_mode        (dut_tx.tm_mode),

    .DataOut             (DataOut),
    .RxValid             (RxValid),
    .RxActive            (RxActive),
    .RxError             (RxError),
    .rx_sop              (rx_sop),
    .rx_eop              (rx_eop),
    .rx_stuff_err        (rx_stuff_err),
    .rx_align_err        (rx_align_err),
    .rx_line_err         (rx_line_err),
    .rx_sync_err         (rx_sync_err),
    .rx_bus_reset        (rx_bus_reset),

    .d_plus              (d_plus),
    .d_minus             (d_minus),
    .recovered_bit_clk   (recovered_bit_clk),
    .cdr_is_hs           (dut_cdr.is_hs),
    .cdr_hs_en           (dut_cdr.u_cdr_hs.en),
    .cdr_fsls_en         (dut_cdr.u_cdr_fs_ls.en),
    .cdr_hs_strobe       (dut_cdr.hs_strobe),
    .cdr_fsls_strobe     (dut_cdr.fsls_strobe),
    .cdr_hs_dp_out       (dut_cdr.hs_dp_out),
    .cdr_hs_dm_out       (dut_cdr.hs_dm_out),
    .cdr_fsls_dp_out     (dut_cdr.fsls_dp_out),
    .cdr_fsls_dm_out     (dut_cdr.fsls_dm_out)
);

