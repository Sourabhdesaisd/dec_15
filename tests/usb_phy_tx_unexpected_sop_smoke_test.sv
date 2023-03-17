// Focused directed test for an unexpected SOP during an unfinished TX packet.
// Place this file in tests/ and include it from usb_tb_pkg.sv AFTER usb_tests.sv.

class usb_phy_tx_unexpected_sop_smoke_test extends usb_base_test;
  `uvm_component_utils(usb_phy_tx_unexpected_sop_smoke_test)

  int accepted_beats;
  int underrun_pulses;
  bit monitor_done;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  // Drive one raw SIE beat and hold all fields stable until an enabled handshake.
  task drive_raw_beat(
    input byte unsigned data,
    input bit           sop,
    input bit           eop
  );
    bit accepted;
    int guard;

    accepted = 1'b0;
    guard    = 0;

    @(negedge vif.clk);
    vif.sie_valid = 1'b1;
    vif.sie_data  = data;
    vif.sie_sop   = sop;
    vif.sie_eop   = eop;

    for (int cycle = 0; cycle < 500000 && !accepted; cycle++) begin
      @(posedge vif.clk);
      guard++;

      if ((vif.sie_clk_en === 1'b1) && (vif.sie_ready === 1'b1)) begin
        accepted = 1'b1;
        accepted_beats++;
        `uvm_info("SOP_SMOKE_ACCEPT",
          $sformatf("accepted beat=%0d data=0x%02h SOP=%0b EOP=%0b at cycle=%0d",
                    accepted_beats, data, sop, eop, vif.cycle_count),
          UVM_LOW)
      end
    end

    if (!accepted) begin
      `uvm_fatal("SOP_SMOKE_TIMEOUT",
        $sformatf("SIE beat data=0x%02h SOP=%0b EOP=%0b was not accepted; waited %0d clocks",
                  data, sop, eop, guard))
    end
  endtask

  task run_phase(uvm_phase phase);
    int cpb;
    int before_wire_count;

    phase.raise_objection(this);
    initialize();

    cpb = usb_model::clocks_per_bit(vif.speed);
    accepted_beats = 0;
    underrun_pulses = 0;
    monitor_done = 1'b0;

    // The two SIE beats below are intentionally malformed: the second beat
    // starts a new packet before the first packet supplied an EOP.
    // diag_mode suppresses only the expected negative-test SIE assertion.
    vif.diag_mode = 1'b1;

    `uvm_info("SOP_SMOKE", "START: first beat 00 SOP=1 EOP=0; second beat 55 SOP=1 EOP=1", UVM_LOW)

    fork
      begin : drive_and_wait
        drive_raw_beat(8'h00, 1'b1, 1'b0);
        drive_raw_beat(8'h55, 1'b1, 1'b1);

        // End the raw SIE presentation after the second beat was accepted.
        @(negedge vif.clk);
        vif.sie_valid = 1'b0;
        vif.sie_sop   = 1'b0;
        vif.sie_eop   = 1'b0;

        // Allow TX abort/EOP handling and return-to-idle to complete.
        for (int n = 0; n < (150 * cpb + 100); n++)
          @(negedge vif.clk);

        monitor_done = 1'b1;
      end

      begin : monitor_underrun
        for (int n = 0; n < 500000; n++) begin
          @(posedge vif.clk);
          if (vif.tx_underrun === 1'b1)
            underrun_pulses++;
          if (monitor_done)
            break;
        end
      end
    join

    if (accepted_beats != 2) begin
      `uvm_error("SOP_SMOKE_ACCEPT_COUNT",
        $sformatf("Expected 2 accepted SIE beats, got %0d", accepted_beats))
    end

    if (underrun_pulses == 0) begin
      `uvm_error("SOP_SMOKE_UNDERRUN",
        "No tx_underrun pulse observed when second SOP interrupted the unfinished packet")
    end

    if (vif.tx_valid !== 1'b0) begin
      `uvm_error("SOP_SMOKE_TX_STUCK",
        "TX did not return to idle after the unexpected-SOP abort")
    end

    `uvm_info("SOP_SMOKE_RESULT",
      $sformatf("accepted_beats=%0d underrun_pulses=%0d tx_valid=%0b",
                accepted_beats, underrun_pulses, vif.tx_valid),
      UVM_LOW)

    // Disable diagnostic mode only after the raw fault stimulus is complete.
    vif.diag_mode = 1'b0;

    // Send one legal packet to prove the TX path recovers after the abort.
    before_wire_count = env.scb.tx_observed.size();
    send_tx(packet(8'h5A));

    if (env.scb.tx_observed.size() != before_wire_count + 1) begin
      `uvm_error("SOP_SMOKE_RECOVERY",
        $sformatf("Expected one recovery frame; wire count before=%0d after=%0d",
                  before_wire_count, env.scb.tx_observed.size()))
    end

    `uvm_info("SOP_SMOKE", "DONE: unexpected SOP checked; recovery packet sent", UVM_LOW)
    phase.drop_objection(this);
  endtask
endclass

