// Focused negative-stimulus extensions. Expected-error observation is separated
// from the normal scoreboard; every fault is followed by a checked clean packet.
class usb_fault_base extends usb_base_test;
  `uvm_component_utils(usb_fault_base)
  covergroup fault_cg with function sample(int speed,int kind,int position);
    option.per_instance=1;
    cp_speed: coverpoint speed {bins ls={0}; bins fs={1}; bins hs={2};}
    cp_kind: coverpoint kind {bins sync_fault={0}; bins se1={1}; bins stuff={2}; bins partial={3}; bins overflow={4};}
    cp_position: coverpoint position {bins early={0}; bins middle={1}; bins late={2};}
    fault_cross: cross cp_speed,cp_kind,cp_position;
  endgroup
  covergroup timing_cg with function sample(int speed,int phase_index,int ppm_bucket);
    option.per_instance=1;
    cp_speed: coverpoint speed {bins ls={0}; bins fs={1}; bins hs={2};}
    cp_phase: coverpoint phase_index {bins phase_bins[]={[0:7]};}
    cp_ppm: coverpoint ppm_bucket {bins negative={-1}; bins zero={0}; bins positive={1};}
    timing_cross: cross cp_speed,cp_phase,cp_ppm;
  endgroup
  function new(string n,uvm_component p); super.new(n,p); fault_cg=new(); timing_cg=new(); endfunction

  task drive_symbols(input logic [1:0] bits[$], input real period_ps, input real jitter_ps=0.0, input real phase_ps=0.0);
    logic [1:0] idle; real dt;
    idle=(vif.speed==HS)?2'b00:usb_model::symbol(vif.speed,1);
    @(negedge vif.clk); #(phase_ps * 1ps);
    foreach(bits[i]) begin
      {vif.analog_dp,vif.analog_dm}=bits[i];
      dt=period_ps + ((i%2==0)?jitter_ps:-jitter_ps);
      if(dt<=0.0) `uvm_fatal("TIMING","nonpositive stimulus bit period")
      #(dt * 1ps);
    end
    {vif.analog_dp,vif.analog_dm}=idle;
  endtask

  task observe_begin();
    env.sie.mon.clear_fault_observation(); env.sie.mon.fault_mode=1;
  endtask
  task observe_end();
    // Give synchronization, elastic buffering and status outputs time to settle.
    repeat(4000) @(negedge vif.clk);
    env.sie.mon.fault_mode=0;
  endtask
  task clean_recovery();
    send_rx(packet(8'h5a,3));
  endtask
  task timed_packet(usb_packet p,real ppm=0.0,real jitter_ps=0.0,real phase_ps=0.0);
    logic [1:0] b[$]; real period_ps;
    period_ps=2083.333333*usb_model::clocks_per_bit(p.speed)*(1.0+ppm/1000000.0);
    usb_model::encode(p,b); env.scb.expected_rx++; env.scb.write_peer_rx(p);
    timing_cg.sample(int'(p.speed),int'(phase_ps/250.0), (ppm<0)?-1:((ppm>0)?1:0));
    drive_symbols(b,period_ps,jitter_ps,phase_ps);
    repeat(4000) @(negedge vif.clk);
  endtask
endclass

class usb_phy_rx_sync_guard_test extends usb_fault_base;
  `uvm_component_utils(usb_phy_rx_sync_guard_test)
  function new(string n,uvm_component p); super.new(n,p); endfunction

  task send_modified_sync(int amount);
    usb_packet p; logic [1:0] bits[$]; real period_ps;
  //  p=packet(8'h96,3); 
  p = packet(8'h00, 3);

    p.data[0] = 8'h3C;
    p.data[1] = 8'h55;
    p.data[2] = 8'hA5;
    usb_model::encode(p,bits);
    period_ps=2083.333333*usb_model::clocks_per_bit(vif.speed);
    if(vif.speed==HS) begin
      // Removing an even number preserves a K at the start of the remainder.
      repeat(amount) bits.delete(0);
    end else begin
      // Extra KJ pairs precede the normal LS/FS SYNC.
      repeat(amount) begin
        bits.push_front(usb_model::symbol(vif.speed,1));
        bits.push_front(usb_model::symbol(vif.speed,0));
      end
    end
    env.scb.expected_rx++; env.scb.write_peer_rx(p);
    drive_symbols(bits,period_ps); repeat(4000) @(negedge vif.clk);
  endtask

  task check_broken_sync(int alternating_symbols, bit expect_sync_error);
    logic [1:0] bits[$]; real period_ps;
    period_ps=2083.333333*usb_model::clocks_per_bit(vif.speed);
    for(int i=0;i<alternating_symbols;i++)
      bits.push_back(usb_model::symbol(vif.speed,(i%2)!=0));
    // SE0 breaks the alternating start before the minimum valid SYNC.
    bits.push_back(2'b00);
    fault_cg.sample(int'(vif.speed),0,0);
    observe_begin(); drive_symbols(bits,period_ps); observe_end();
    if(env.sie.mon.fault_bytes.size()!=0 || env.sie.mon.saw_active)
      `uvm_error("PHY08_GHOST",$sformatf("Broken SYNC of %0d symbols created packet activity",alternating_symbols))
    if(expect_sync_error && !env.sie.mon.saw_sync)
      `uvm_error("PHY08_SYNC_ERR",$sformatf("Missing rx_sync_err after %0d-symbol broken SYNC",alternating_symbols))
    if(!expect_sync_error && env.sie.mon.saw_sync)
      `uvm_error("PHY08_SYNC_ERR",$sformatf("Unexpected rx_sync_err after %0d-symbol broken SYNC",alternating_symbols))
    // Each negative case is followed by a scoreboard-checked clean packet.
    clean_recovery();
  endtask

  task run_phase(uvm_phase phase);
    phase.raise_objection(this); initialize();
    `uvm_info("PHY08_CASE","Checking nominal SYNC and SYNC-like data",UVM_LOW)
    send_rx(packet(8'h80,3));
    if(vif.speed==HS) begin
      `uvm_info("PHY08_CASE","Checking HS SYNC lengths 32 to 12",UVM_LOW)
      for(int drop=0;drop<=20;drop+=4) send_modified_sync(drop);
    end else begin
      `uvm_info("PHY08_CASE","Checking nominal and extended LS/FS SYNC",UVM_LOW)
      for(int pairs=0;pairs<=4;pairs++) send_modified_sync(pairs);
    end
    `uvm_info("PHY08_CASE","Checking broken SYNC qualification and recovery",UVM_LOW)
    check_broken_sync(3,0);
    check_broken_sync(5,1);
    phase.drop_objection(this);
  endtask
endclass

class usb_phy_rx_eop_line_fault_test extends usb_fault_base;
  `uvm_component_utils(usb_phy_rx_eop_line_fault_test)
  function new(string n,uvm_component p); super.new(n,p); endfunction

  // Exercise both HS EOP lengths and verify that each is followed by a
  // separately received packet. The scoreboard compares the received bytes.
  task check_hs_eop_and_rearm(bit sof_eop);
    usb_packet p;
    logic [1:0] bits[$];
    int eop_len, before_count, active_rises, sop_count, eop_count;
    bit finished, previous_active, bad_error, unknown_status;

    if (vif.speed != HS) return;
    eop_len = sof_eop ? 40 : 8;
    p = packet(sof_eop ? 8'ha5 : 8'h3c, 3);
    p.sof = sof_eop;
    p.data[1] = 8'h00;
    p.data[2] = 8'h10;
    usb_model::encode(p, bits);
    if (bits.size() < 32 + eop_len)
      `uvm_fatal("PHY09_HS_SETUP", "Encoded HS stimulus is too short")
    for (int i=bits.size()-eop_len; i<bits.size(); i++)
      if (bits[i] !== bits[bits.size()-eop_len])
        `uvm_fatal("PHY09_HS_SETUP", "HS EOP stimulus is not a constant symbol run")
    if (bits[bits.size()-eop_len] === bits[bits.size()-eop_len-1])
      `uvm_fatal("PHY09_HS_SETUP", "HS EOP stimulus lacks its initial transition")

    before_count = env.scb.rx_observed.size();
    active_rises=0; sop_count=0; eop_count=0;
    previous_active=0; bad_error=0; unknown_status=0; finished=0;
    `uvm_info("PHY09_HS_CASE", $sformatf("Driving HS %s EOP: %0d symbols, %0d data bytes", sof_eop ? "SOF-style" : "normal", eop_len, p.data.size()), UVM_LOW)
    fork
      begin
        send_rx(p);
        @(negedge vif.clk);
        finished=1;
      end
      begin
        while (!finished) begin
          @(posedge vif.clk);
          if (vif.rst_n && vif.sie_clk_en) begin
            if ($isunknown({vif.rx_active,vif.rx_valid,vif.rx_sop,vif.rx_eop})) unknown_status=1;
            if (vif.rx_active === 1'b1 && previous_active === 1'b0) active_rises++;
            previous_active = (vif.rx_active === 1'b1);
            if (vif.rx_sop === 1'b1 && vif.rx_valid !== 1'b1) bad_error=1;
            if (vif.rx_eop === 1'b1 && vif.rx_valid !== 1'b1) bad_error=1;
            if (vif.rx_valid === 1'b1 && vif.rx_sop === 1'b1) sop_count++;
            if (vif.rx_valid === 1'b1 && vif.rx_eop === 1'b1) eop_count++;
            if (vif.rx_active === 1'b1 &&
                (vif.rx_error !== 1'b0 || vif.rx_stuff_err !== 1'b0 || vif.rx_line_err !== 1'b0)) bad_error=1;
          end
        end
      end
    join
    if (unknown_status || bad_error)
      `uvm_error("PHY09_HS_STATUS", "Unknown RX status, unqualified marker, or RX error during legal HS traffic")
    if (active_rises != 1 || sop_count != 1 || eop_count != 1)
      `uvm_error("PHY09_HS_MARKERS", $sformatf("Expected one RX interval and one SOP/EOP; got active=%0d SOP=%0d EOP=%0d", active_rises, sop_count, eop_count))
    if (env.scb.rx_observed.size() != before_count+1)
      `uvm_error("PHY09_HS_PACKET", $sformatf("Expected one packet; observed %0d", env.scb.rx_observed.size()-before_count))
    if (vif.rx_active !== 1'b0)
      `uvm_error("PHY09_HS_IDLE", "RX remained active after HS EOP and idle")
    `uvm_info("PHY09_HS_RESULT", $sformatf("EOP symbols=%0d RX intervals=%0d SOP=%0d EOP=%0d packets=%0d", eop_len, active_rises, sop_count, eop_count, env.scb.rx_observed.size()-before_count), UVM_LOW)
    // A fresh packet after idle checks that reception is rearmed. The normal
    // scoreboard checks its payload and detects missing or extra packets.
    before_count = env.scb.rx_observed.size();
    clean_recovery();
    if (env.scb.rx_observed.size() != before_count+1)
      `uvm_error("PHY09_HS_REARM", $sformatf("Expected one recovery packet; observed %0d", env.scb.rx_observed.size()-before_count))
  endtask


  task check_normal_eop(int se0_symbols);
    usb_packet p; logic [1:0] bits[$]; real period_ps;
  //  p=packet(8'h3c,3); 
    p = packet(8'h00, 3);

    // Set the bytes you want to send
    p.data[0] = 8'h3C;
    p.data[1] = 8'h55;
    p.data[2] = 8'hA5;
    p.data[3] = 8'h3C;
    
    
    
    usb_model::encode(p,bits);
    period_ps=2083.333333*usb_model::clocks_per_bit(vif.speed);
    if(vif.speed!=HS) begin
      // Replace the nominal SE0, SE0, J with the selected SE0 width and J.
      repeat(3) void'(bits.pop_back());
      repeat(se0_symbols) bits.push_back(2'b00);
      bits.push_back(usb_model::symbol(vif.speed,1));
    end
    `uvm_info("PHY09_EOP",$sformatf("speed=%0d SE0 symbols=%0d",vif.speed,se0_symbols),UVM_LOW)
    env.scb.expected_rx++; env.scb.write_peer_rx(p);
    `uvm_info("RX_TRACE", $sformatf("BEFORE normal EOP: SE0 symbols=%0d, observed=%0d", se0_symbols, env.scb.rx_observed.size()), UVM_LOW)
    drive_symbols(bits,period_ps); repeat(4000) @(negedge vif.clk);
    `uvm_info("RX_TRACE",$sformatf("AFTER normal EOP: SE0 symbols=%0d, observed=%0d", se0_symbols, env.scb.rx_observed.size()),UVM_LOW)
  endtask

  task check_fault(int kind,int pos);
    usb_packet p; logic [1:0] bits[$],hold_state;
    int cpb,sync_len,eop_len,index;
    cpb=usb_model::clocks_per_bit(vif.speed);
    sync_len=(vif.speed==HS)?32:8;
    eop_len=(vif.speed==HS)?8:3;
    p=packet(8'h00,16); usb_model::encode(p,bits);
    case(pos) 0:index=sync_len+4; 1:index=sync_len+60; default:index=sync_len+116; endcase
    case(kind)
      0: bits[index]=2'b11; // SE1 within the data field
      1: repeat(eop_len) void'(bits.pop_back()); // missing EOP
      2: begin // stuck differential symbol; HS may interpret this as EOP
        hold_state=bits[index-1];
        for(int i=index;i<index+20 && i<bits.size()-eop_len;i++) bits[i]=hold_state;
      end
      3: begin // invalid LS/FS SE0-to-K EOP
        bits[bits.size()-1]=usb_model::symbol(vif.speed,0);
      end
      default: `uvm_fatal("PHY09_SETUP","Unknown fault kind")
    endcase
    `uvm_info("PHY09_FAULT",$sformatf("speed=%0d kind=%0d position=%0d",vif.speed,kind,pos),UVM_LOW)
    if(kind==0) fault_cg.sample(int'(vif.speed),1,pos);
    observe_begin(); drive_symbols(bits,2083.333333*cpb); observe_end();
    if(vif.rx_active!==1'b0)
      `uvm_error("PHY09_TIMEOUT","RX remained active after the fault and settling period")
    if(env.sie.mon.fault_active_rises>1)
      `uvm_error("PHY09_GHOST",$sformatf("Observed %0d active intervals after one fault",env.sie.mon.fault_active_rises))
    if((kind==0 || kind==3) && !env.sie.mon.saw_line && !env.sie.mon.saw_error)
      `uvm_error("PHY09_LINE","Expected line or aggregate error was not observed")
    if(kind==2 && vif.speed!=HS && !env.sie.mon.saw_stuff && !env.sie.mon.saw_error)
      `uvm_error("PHY09_STUCK","LS/FS stuck-symbol violation was not reported")
    // A missing EOP or HS same-polarity run can terminate through different
    // mechanisms; require bounded idle and a correctly received next packet.
    `uvm_info("RX_TRACE", $sformatf("BEFORE recovery: fault kind=%0d position=%0d, observed=%0d", kind, pos, env.scb.rx_observed.size()), UVM_LOW)
    if (kind == 1 && vif.speed != HS) begin
  `uvm_info("PHY09_IDLE_WAIT",
    "Waiting 16 bit times at idle before the recovery packet",
    UVM_LOW)

  repeat (16 * cpb) @(negedge vif.clk);
end
    clean_recovery();
    `uvm_info("RX_TRACE", $sformatf("AFTER recovery: fault kind=%0d position=%0d, observed=%0d", kind, pos, env.scb.rx_observed.size()), UVM_LOW)
  endtask

  // Check short drain after SE1 and reject a SYNC-like tail.
  task check_se1_drain_tail();
    usb_packet p;
    logic [1:0] bits[$];
    logic [1:0] j, k, tail[8];
    int cpb, guard, samples, prefix_len;

    if (vif.speed == HS) return;
    cpb = usb_model::clocks_per_bit(vif.speed);
    j = usb_model::symbol(vif.speed, 1);
    k = usb_model::symbol(vif.speed, 0);
    tail[0]=k; tail[1]=j; tail[2]=k; tail[3]=j;
    tail[4]=k; tail[5]=j; tail[6]=k; tail[7]=k;
    p = packet(8'h00, 16);
    usb_model::encode(p, bits);
    prefix_len = 8 + 24;
    if (bits.size() <= prefix_len)
      `uvm_fatal("SE1_DRAIN_SETUP", "Encoded source packet too short")

    observe_begin();
    for (int i=0; i<prefix_len; i++) begin
      @(negedge vif.clk);
      {vif.analog_dp,vif.analog_dm}=bits[i];
      repeat(cpb-1) @(negedge vif.clk);
    end
    @(negedge vif.clk);
    {vif.analog_dp,vif.analog_dm}=2'b11;
    guard=0;
    while (vif.ctrl_drain !== 1'b1 && guard < cpb*8+100) begin
      @(negedge vif.clk);
      guard++;
    end
    if (vif.ctrl_drain !== 1'b1)
      `uvm_fatal("SE1_DRAIN_ENTRY", "SE1 did not cause drain")

    for (int i=0; i<8; i++) begin
      @(negedge vif.clk);
      {vif.analog_dp,vif.analog_dm}=tail[i];
      repeat(cpb-1) begin
        @(negedge vif.clk);
        if (vif.ctrl_drain !== 1'b1 || vif.ctrl_sync_search_en !== 1'b0)
          `uvm_error("SE1_DRAIN_TAIL", $sformatf("Drain/search lost during tail symbol %0d",i))
      end
    end

    @(negedge vif.clk);
    {vif.analog_dp,vif.analog_dm}=j;
    guard=0; samples=0;
    while (vif.ctrl_drain === 1'b1 && guard < cpb*24+100) begin
      @(posedge vif.clk);
      if (vif.cdr_strobe === 1'b1 && vif.ctrl_line_j === 1'b1)
        samples++;
      #1fs;
      if (samples < 8 && vif.ctrl_drain !== 1'b1)
        `uvm_error("SE1_DRAIN_EARLY", $sformatf("Drain cleared after %0d J samples",samples))
      guard++;
    end
    if (vif.ctrl_drain !== 1'b0)
      `uvm_fatal("SE1_DRAIN_TIMEOUT", "Drain failed to clear")
    if (samples != 8)
      `uvm_error("SE1_DRAIN_BOUNDARY", $sformatf("Expected 8 J samples; observed %0d",samples))
    observe_end();
    if (!env.sie.mon.saw_line && !env.sie.mon.saw_error)
      `uvm_error("SE1_DRAIN_STATUS", "Expected RX line or aggregate error")
    if (env.sie.mon.fault_active_rises != 1)
      `uvm_error("SE1_DRAIN_GHOST", $sformatf("Expected one active interval; observed %0d",env.sie.mon.fault_active_rises))
    `uvm_info("SE1_DRAIN_RESULT", $sformatf("speed=%0d J_samples=%0d active_intervals=%0d line_error=%0b",vif.speed,samples,env.sie.mon.fault_active_rises,env.sie.mon.saw_line),UVM_LOW)
    clean_recovery();
  endtask

  task check_bus_reset_during_drain();
    usb_packet p;
    logic [1:0] bits[$];
    logic [1:0] j_state;
    int cpb, prefix_len, guard;
    bit saw_drain_clear, saw_bus_reset;
    if (vif.speed == HS) return;
    cpb = usb_model::clocks_per_bit(vif.speed);
    j_state = usb_model::symbol(vif.speed, 1);
    p = packet(8'h00, 16);
    usb_model::encode(p, bits);
    prefix_len = 8 + 24;
    if (bits.size() <= prefix_len)
      `uvm_fatal("DRAIN_RESET_SETUP", "Encoded packet is too short")
    `uvm_info("DRAIN_RESET_START", $sformatf("Starting bus-reset-during-drain scenario at speed=%0d", vif.speed), UVM_LOW)
    observe_begin();
    for (int i=0; i<prefix_len; i++) begin
      @(negedge vif.clk);
      {vif.analog_dp, vif.analog_dm} = bits[i];
      repeat (cpb-1) @(negedge vif.clk);
    end
    @(negedge vif.clk);
    {vif.analog_dp, vif.analog_dm} = 2'b11;
    guard=0;
    while (vif.ctrl_drain !== 1'b1 && guard < cpb*8+100) begin
      @(negedge vif.clk); guard++;
    end
    if (vif.ctrl_drain !== 1'b1)
      `uvm_fatal("DRAIN_RESET_ENTRY", "SE1 did not cause RX drain")
    if (vif.ctrl_sync_search_en !== 1'b0)
      `uvm_error("DRAIN_RESET_SEARCH", "SYNC search enabled during drain")
    `uvm_info("DRAIN_RESET_ENTRY", "RX drain entered after SE1", UVM_LOW)
    @(negedge vif.clk);
    {vif.analog_dp, vif.analog_dm} = 2'b00;
    guard=0; saw_drain_clear=0; saw_bus_reset=0;
    while (!saw_bus_reset && guard < 480*20) begin
      @(negedge vif.clk);
      if (vif.ctrl_drain === 1'b0) saw_drain_clear=1;
      if (vif.rx_bus_reset === 1'b1) saw_bus_reset=1;
      guard++;
    end
    if (!saw_drain_clear)
      `uvm_error("DRAIN_RESET_CLEAR", "Drain did not clear after SE0")
    else
      `uvm_info("DRAIN_RESET_CLEAR", "Drain cleared after SE0", UVM_LOW)
    if (!saw_bus_reset)
      `uvm_fatal("DRAIN_RESET_ASSERT", "Sustained SE0 did not assert rx_bus_reset")
    `uvm_info("DRAIN_RESET_ASSERT", "Sustained SE0 asserted rx_bus_reset", UVM_LOW)
    @(negedge vif.clk);
    {vif.analog_dp, vif.analog_dm} = j_state;
    guard=0;
    while (vif.rx_bus_reset !== 1'b0 && guard < 480*20) begin
      @(negedge vif.clk); guard++;
    end
    if (vif.rx_bus_reset !== 1'b0)
      `uvm_error("DRAIN_RESET_RELEASE", "rx_bus_reset did not clear after returning to J")
    if (vif.ctrl_drain !== 1'b0)
      `uvm_error("DRAIN_RESET_STUCK", "Drain remained active after reset")
    observe_end();
    if (!env.sie.mon.saw_line && !env.sie.mon.saw_error)
      `uvm_error("DRAIN_RESET_STATUS", "Initial SE1 did not produce a line or aggregate error")
    if (env.sie.mon.fault_active_rises > 1)
      `uvm_error("DRAIN_RESET_GHOST", $sformatf("Observed %0d RX active intervals", env.sie.mon.fault_active_rises))
    `uvm_info("DRAIN_RESET_RESULT", $sformatf("speed=%0d drain_cleared=%0b reset_seen=%0b active_intervals=%0d", vif.speed, saw_drain_clear, saw_bus_reset, env.sie.mon.fault_active_rises), UVM_LOW)
    clean_recovery();
  endtask

  task run_phase(uvm_phase phase);
    phase.raise_objection(this); initialize();
    if(vif.speed==HS) begin
      check_hs_eop_and_rearm(0);
      check_hs_eop_and_rearm(1);
      check_normal_eop(0);
    end
    else begin
      check_normal_eop(1); check_normal_eop(2); check_normal_eop(3);
    end
    for(int pos=0;pos<3;pos++) begin
      check_fault(0,pos);
      check_fault(2,pos);
    end
    check_fault(1,0);
    if(vif.speed!=HS) begin
      check_fault(3,0);
      check_se1_drain_tail();
      check_bus_reset_during_drain();
    end
    phase.drop_objection(this);
  endtask
endclass

class usb_phy_rx_stuff_align_test extends usb_fault_base;
  `uvm_component_utils(usb_phy_rx_stuff_align_test)
  function new(string n,uvm_component p); super.new(n,p); endfunction

  task valid_boundary_packets();
    usb_packet p;
    // SYNC/data seam, last-bit stuffing, and repeated stuffing.
    send_rx(packet(8'h1f)); send_rx(packet(8'hfc)); send_rx(packet(8'hff,16));
    for(int trailing=0;trailing<=6;trailing++) begin
      for(int leading=0;leading<=6;leading++) begin
        p=packet(8'h00,2);
        p.data[0]=(trailing==0)?8'h00:byte'(8'hff << (8-trailing));
        p.data[1]=(leading==0)?8'h00:byte'((1<<leading)-1);
        send_rx(p);
      end
    end
  endtask

  // PHY-10 stuffing fault check, aligned to the designer's RX contract.
  // Positive traffic and partial-byte/dribble tasks remain unchanged.
  task inject_stuff_fault(int position);
    usb_packet p;
    logic [1:0] bits[$],previous;
    logic [7:0] actual_bytes[$];
    int candidates[$],candidate_data_bits[$];
    int sync_len,eop_len,ones,choice,slot,data_bits,expected_bytes;
    int sie_cycle,active_rises,active_falls,sop_count,eop_count;
    int sop_byte_index,eop_byte_index,eop_cycle,status_cycle,error_high_cycles;
    bit fault_done,active_prev,last_active_error,last_active_stuff;
    bit saw_hs_error,saw_hs_stuff,saw_align;

    p=packet(8'hff,16); usb_model::encode(p,bits);
    sync_len=(vif.speed==HS)?32:8; eop_len=(vif.speed==HS)?8:3;
    ones=1; previous=bits[sync_len-1]; data_bits=0;
    // Derive the number of complete source bytes before each injected fault.
    for(int i=sync_len;i<bits.size()-eop_len;i++) begin
      if(ones==6) begin
        if(bits[i]===previous)
          `uvm_fatal("PHY10_SETUP","Expected stuffed transition missing in source")
        candidates.push_back(i); candidate_data_bits.push_back(data_bits);
        ones=0; previous=bits[i];
      end else begin
        if(bits[i]===previous) ones++; else ones=0;
        previous=bits[i]; data_bits++;
      end
    end
    if(candidates.size()<3) `uvm_fatal("PHY10_SETUP","Insufficient stuffing positions")
    case(position)
      0:slot=0;
      1:slot=candidates.size()/2;
      default:slot=candidates.size()-1;
    endcase
    choice=candidates[slot]; expected_bytes=candidate_data_bits[slot]/8;
    // Suppress the stuffed-zero transition: the resulting eighth identical
    // line symbol is a stuffing violation in LS/FS and EOP-like in HS.
    bits[choice]=bits[choice-1];
    `uvm_info("PHY10_INJECT",$sformatf("speed=%0d position=%0d symbol=%0d valid_data_bits_before_fault=%0d expected_complete_bytes=%0d",vif.speed,position,choice,candidate_data_bits[slot],expected_bytes),UVM_LOW)
    fault_cg.sample(int'(vif.speed),2,position);

    actual_bytes.delete(); sie_cycle=0; active_rises=0; active_falls=0;
    sop_count=0; eop_count=0; sop_byte_index=-1; eop_byte_index=-1; eop_cycle=-1; status_cycle=-1;
    error_high_cycles=0; fault_done=0; active_prev=0;
    last_active_error=0; last_active_stuff=0;
    saw_hs_error=0; saw_hs_stuff=0; saw_align=0;
    observe_begin();
    fork
      begin
        drive_symbols(bits,2083.333333*usb_model::clocks_per_bit(vif.speed));
        observe_end(); fault_done=1;
      end
      begin
        while(!fault_done) begin
          @(posedge vif.clk);
          // Match the SIE monitor: observe the SIE-facing snapshot at each
          // enabled edge. The following sample shows the preceding update.
          if(vif.rst_n===1'b1 && vif.sie_clk_en===1'b1) begin
            sie_cycle++;
            if(vif.rx_active===1'b1 && !active_prev) active_rises++;
            if(vif.rx_active===1'b0 && active_prev) begin
              active_falls++;
              if(vif.speed!=HS && (!last_active_error || !last_active_stuff))
                `uvm_error("PHY10_END_STATUS","Last active SIE cycle did not carry both RxError and rx_stuff_err")
            end
            if(vif.speed!=HS && active_falls>0 && vif.rx_active===1'b0 && vif.rx_stuff_err!==1'b1)
              `uvm_error("PHY10_STICKY","rx_stuff_err did not remain asserted after the faulted packet")
            if($isunknown({vif.rx_active,vif.rx_valid,vif.rx_error,vif.rx_sop,vif.rx_eop}))
              `uvm_error("PHY10_UNKNOWN","Unknown RX active/valid/error or packet markers")
            if((vif.rx_sop===1'b1 || vif.rx_eop===1'b1) && vif.rx_valid!==1'b1)
              `uvm_error("PHY10_TAG","SOP/EOP tag asserted without RxValid")
            if(vif.rx_valid===1'b1) begin
              if(vif.rx_active!==1'b1) `uvm_error("PHY10_ACTIVE","RxValid asserted outside RxActive")
              if(vif.rx_sop===1'b1) begin sop_count++; sop_byte_index=actual_bytes.size(); end
              if(vif.rx_eop===1'b1) begin
                eop_count++; eop_byte_index=actual_bytes.size(); eop_cycle=sie_cycle;
              end
              actual_bytes.push_back(vif.data_out);
            end
            if(vif.rx_active===1'b1) begin
              if($isunknown({vif.rx_error,vif.rx_stuff_err,vif.rx_align_err}))
                `uvm_error("PHY10_STATUS_X","Unknown RX packet status while active")
              last_active_error=(vif.rx_error===1'b1);
              last_active_stuff=(vif.rx_stuff_err===1'b1);
              if(vif.rx_error===1'b1) begin error_high_cycles++; status_cycle=sie_cycle; end
              if(vif.rx_align_err===1'b1) saw_align=1;
              if(vif.speed==HS) begin
                if(vif.rx_error===1'b1) saw_hs_error=1;
                if(vif.rx_stuff_err===1'b1) saw_hs_stuff=1;
              end
            end
            active_prev=(vif.rx_active===1'b1);
          end
        end
      end
    join

    `uvm_info("PHY10_RESULT",$sformatf("speed=%0d position=%0d expected_bytes=%0d actual_bytes=%0d active_rises=%0d active_falls=%0d SOP=%0d EOP=%0d RxError_cycles=%0d last_active_RxError=%0b last_active_stuff_err=%0b align_seen=%0b",vif.speed,position,expected_bytes,actual_bytes.size(),active_rises,active_falls,sop_count,eop_count,error_high_cycles,last_active_error,last_active_stuff,saw_align),UVM_LOW)
    if(active_rises!=1 || active_falls!=1 || vif.rx_active!==1'b0)
      `uvm_error("PHY10_ACTIVITY",$sformatf("Expected one complete RxActive interval; rises=%0d falls=%0d final=%b",active_rises,active_falls,vif.rx_active))
    if(actual_bytes.size()!=expected_bytes)
      `uvm_error("PHY10_BYTE_COUNT",$sformatf("Expected %0d complete bytes before violation, observed %0d",expected_bytes,actual_bytes.size()))
    foreach(actual_bytes[i]) begin
      if(i<p.data.size()) begin
        `uvm_info("PHY10_BYTE",$sformatf("position=%0d byte=%0d expected=%02x actual=%02x %s",position,i,p.data[i],actual_bytes[i],(actual_bytes[i]===p.data[i])?"MATCH":"MISMATCH"),UVM_LOW)
        if(actual_bytes[i]!==p.data[i])
          `uvm_error("PHY10_PREFIX",$sformatf("byte=%0d expected=%02x actual=%02x",i,p.data[i],actual_bytes[i]))
      end
    end
    if(expected_bytes==0) begin
      if(sop_count!=0 || eop_count!=0 || actual_bytes.size()!=0)
        `uvm_error("PHY10_EMPTY_TAG","No complete byte expected: RxValid/SOP/EOP must not be emitted")
    end else begin
      if(sop_count!=1 || sop_byte_index!=0 || eop_count!=1 || eop_byte_index!=actual_bytes.size()-1)
        `uvm_error("PHY10_MARKERS",$sformatf("Expected SOP on first and EOP on last delivered byte; SOP=%0d SOP_index=%0d EOP=%0d EOP_index=%0d bytes=%0d",sop_count,sop_byte_index,eop_count,eop_byte_index,actual_bytes.size()))
    end
    if(vif.speed==HS) begin
      if(saw_hs_error || saw_hs_stuff || error_high_cycles!=0)
        `uvm_error("PHY10_HS_STATUS","HS EOP-like violation must not set RxError or rx_stuff_err")
      `uvm_info("PHY10_HS_SCOPE","Observed early packet closure; CRC/PID/length rejection belongs to protocol-layer verification and is not checked here",UVM_LOW)
    end else begin
      if(error_high_cycles!=1 || !last_active_error || !last_active_stuff)
        `uvm_error("PHY10_LSFS_STATUS",$sformatf("Expected both errors in last active cycle and one RxError cycle; error_cycles=%0d RxError=%0b stuff=%0b",error_high_cycles,last_active_error,last_active_stuff))
      if(expected_bytes>0 && eop_cycle>=0 && status_cycle!=eop_cycle+1)
        `uvm_error("PHY10_STATUS_ORDER",$sformatf("Expected status one SIE update after rx_eop: EOP=%0d status=%0d",eop_cycle,status_cycle))
      `uvm_info("PHY10_BAD_PACKET","LS/FS: all bytes from this malformed packet are invalid, including complete prefix bytes",UVM_LOW)
    end
    // Faulted bytes stay out of the normal scoreboard; a separate clean
    // packet is committed to it, so missing or corrupted recovery still fails.
    clean_recovery();
  endtask

  task inject_partial_byte(int position);
    usb_packet p; logic [1:0] bits[$]; int sync_len,index;
    p=packet(8'h00,16); usb_model::encode(p,bits);
    sync_len=(vif.speed==HS)?32:8;
    case(position) 0:index=sync_len+7; 1:index=sync_len+63; default:index=sync_len+119; endcase
    bits.delete(index);
    `uvm_info("PHY10_ALIGN",$sformatf("speed=%0d position=%0d",vif.speed,position),UVM_LOW)
    fault_cg.sample(int'(vif.speed),3,position);
    observe_begin(); drive_symbols(bits,2083.333333*usb_model::clocks_per_bit(vif.speed)); observe_end();
    if(!env.sie.mon.saw_align)
      `uvm_error("PHY10_ALIGN","Partial-byte stream did not set alignment status")
    clean_recovery();
  endtask

  task check_fsls_dribble();
    usb_packet p; logic [1:0] bits[$]; int eop;
    p=packet(8'h00); usb_model::encode(p,bits); eop=bits.size()-3;
    bits.insert(eop,bits[eop-1]);
    env.scb.expected_rx++; env.scb.write_peer_rx(p);
    drive_symbols(bits,2083.333333*usb_model::clocks_per_bit(vif.speed));
    repeat(4000) @(negedge vif.clk); clean_recovery();
  endtask

  task run_phase(uvm_phase phase);
    phase.raise_objection(this); initialize();
    `uvm_info("PHY10_CASE","Legal stuffing boundary packets",UVM_LOW)
    valid_boundary_packets();
    for(int position=0;position<3;position++) begin
      inject_stuff_fault(position);
      inject_partial_byte(position);
    end
    if(vif.speed!=HS) check_fsls_dribble();
    phase.drop_objection(this);
  endtask
endclass

class usb_phy_rx_elastic_overflow_test extends usb_fault_base;
  `uvm_component_utils(usb_phy_rx_elastic_overflow_test)
  function new(string n,uvm_component p); super.new(n,p); endfunction

  task overflow_case(int length, bit inject_line_error);
    logic [1:0] bits[$]; usb_packet p; int sync_len, fault_index;
    // Zero bytes avoid stuffing, so the injected SE1 location is predictable.
    p=packet(8'h00,length); usb_model::encode(p,bits);
    sync_len=(vif.speed==HS)?32:8;
    if(inject_line_error) begin
      // 20 completed byte times allow the default buffer to fill first.
      fault_index=sync_len+20*8;
      bits[fault_index]=2'b11;
    end
    `uvm_info("PHY13_CASE",$sformatf("speed=%0d bytes=%0d line_error=%0b",vif.speed,length,inject_line_error),UVM_LOW)
    fault_cg.sample(int'(vif.speed),4,1);
    observe_begin(); @(negedge vif.clk); vif.sie_gate=0;
    drive_symbols(bits,2083.333333*usb_model::clocks_per_bit(vif.speed));
    // Let the packet end and its status reach the buffer before releasing SIE.
    repeat(4000) @(negedge vif.clk);
    vif.sie_gate=1; observe_end();
    if(!env.sie.mon.saw_overflow || !env.sie.mon.saw_error)
      `uvm_error("PHY13_OVERFLOW","Expected overflow cause and aggregate RxError")
    if(inject_line_error && !env.sie.mon.saw_line)
      `uvm_error("PHY13_LINE","Expected line error together with overflow")
    if(env.sie.mon.fault_bytes.size()==0 || env.sie.mon.fault_bytes.size()>=p.data.size())
      `uvm_error("PHY13_COUNT",$sformatf("Expected nonempty truncated packet; received=%0d source=%0d",env.sie.mon.fault_bytes.size(),p.data.size()))
    for(int i=0;i<env.sie.mon.fault_bytes.size() && i<p.data.size();i++) begin
      if(env.sie.mon.fault_bytes[i]!==p.data[i])
        `uvm_error("PHY13_ORDER",$sformatf("byte=%0d expected=%02x actual=%02x",i,p.data[i],env.sie.mon.fault_bytes[i]))
    end
    if(vif.rx_active!==1'b0)
      `uvm_error("PHY13_END","RX remained active after overflow was drained")
    // The following packet is compared by the normal RX scoreboard.
    clean_recovery();
    if(vif.rx_eb_overflow!==1'b0)
      `uvm_error("PHY13_STALE","Overflow status did not clear for the next packet")
  endtask

  task run_phase(uvm_phase phase);
    phase.raise_objection(this); initialize();
    // Prime the token pointers with short packets before overflow cases.
    for(int i=0;i<8;i++) send_rx(packet(byte'(i),3));
    overflow_case(32,0);
    for(int i=0;i<4;i++) send_rx(packet(byte'(i+8),3));
    overflow_case(48,0);
    for(int i=0;i<4;i++) send_rx(packet(byte'(i+12),3));
    overflow_case(64,1);
    phase.drop_objection(this);
  endtask
endclass




class usb_phy_rx_encoding_error_test extends usb_phy_rx_stuff_align_test;
  `uvm_component_utils(usb_phy_rx_encoding_error_test)
  function new(string n,uvm_component p); super.new(n,p); endfunction

  task inject_broken_sync(int position);
    logic [1:0] bits[$]; int alternating;
    // Break at three qualified but incomplete SYNC lengths. The supported
    // minimum is longer in HS than in LS/FS.
    alternating=(vif.speed==HS)?(5+2*position):(5+position);
    for(int i=0;i<alternating;i++)
      bits.push_back(usb_model::symbol(vif.speed,(i%2)!=0));
    bits.push_back(2'b00);
    `uvm_info("PHY26_SYNC",$sformatf("speed=%0d position=%0d alternating symbols=%0d",vif.speed,position,alternating),UVM_LOW)
    fault_cg.sample(int'(vif.speed),0,position);
    observe_begin(); drive_symbols(bits,2083.333333*usb_model::clocks_per_bit(vif.speed)); observe_end();
    if(!env.sie.mon.saw_sync)
      `uvm_error("PHY26_SYNC","Qualified broken SYNC did not report rx_sync_err")
    if(env.sie.mon.saw_active || env.sie.mon.fault_bytes.size()!=0)
      `uvm_error("PHY26_GHOST","Broken SYNC generated RX packet activity")
    clean_recovery();
  endtask

  task run_phase(uvm_phase phase);
    phase.raise_objection(this); initialize();
    `uvm_info("PHY26_CASE","Legal stuffing boundaries",UVM_LOW)
    valid_boundary_packets();
    for(int position=0;position<3;position++) begin
      `uvm_info("PHY26_CASE",$sformatf("Encoding fault position=%0d",position),UVM_LOW)
      inject_broken_sync(position);
      inject_stuff_fault(position);
      inject_partial_byte(position);
    end
    if(vif.speed!=HS) begin
      `uvm_info("PHY26_CASE","LS/FS dribble",UVM_LOW)
      check_fsls_dribble();
    end
    phase.drop_objection(this);
  endtask
endclass
class usb_phy_rx_line_reset_error_test extends usb_phy_rx_eop_line_fault_test;
  `uvm_component_utils(usb_phy_rx_line_reset_error_test)
  function new(string n,uvm_component p); super.new(n,p); endfunction

  task check_reset_or_idle();
    logic [1:0] idle; bit saw_reset; int cpb;
    cpb=usb_model::clocks_per_bit(vif.speed);
    idle=(vif.speed==HS)?2'b00:usb_model::symbol(vif.speed,1);
    saw_reset=0;
    if(vif.speed==HS) begin
      // HS idle SE0 alone is not the LS/FS reset indication.
      @(negedge vif.clk); {vif.analog_dp,vif.analog_dm}=2'b00;
      repeat(4000) begin @(negedge vif.clk); if(vif.rx_bus_reset!==1'b0) saw_reset=1; end
      if(saw_reset) `uvm_error("PHY27_HS_IDLE","HS idle asserted or made bus-reset status unknown")
      clean_recovery();
    end else begin
      // Use margin around the detector threshold because CDR and SIE add latency.
      @(negedge vif.clk); {vif.analog_dp,vif.analog_dm}=2'b00;
      repeat(800) begin @(negedge vif.clk); if(vif.rx_bus_reset===1'b1) saw_reset=1; end
      {vif.analog_dp,vif.analog_dm}=idle;
      repeat(3*cpb+32) begin @(negedge vif.clk); if(vif.rx_bus_reset===1'b1) saw_reset=1; end
      if(saw_reset || vif.rx_bus_reset!==1'b0) `uvm_error("PHY27_EARLY","Short SE0 asserted reset status")
      clean_recovery(); saw_reset=0;
      @(negedge vif.clk); {vif.analog_dp,vif.analog_dm}=2'b00;
      repeat(2400) begin @(negedge vif.clk); if(vif.rx_bus_reset===1'b1) saw_reset=1; end
      if(!saw_reset || vif.rx_bus_reset!==1'b1) `uvm_error("PHY27_RESET","Long SE0 did not assert reset status")
      {vif.analog_dp,vif.analog_dm}=idle;
      repeat(3*cpb+32) @(negedge vif.clk);
      if(vif.rx_bus_reset!==1'b0) `uvm_error("PHY27_CLEAR","Reset status did not clear after idle")
      clean_recovery();
    end
  endtask

  task run_phase(uvm_phase phase);
    phase.raise_objection(this); initialize();
    `uvm_info("PHY27_CASE","Normal EOP, fault positions and recovery",UVM_LOW)
    if(vif.speed==HS) check_normal_eop(0); else check_normal_eop(2);
    // Inherited PHY-09 helper sends the remainder of the packet and checks
    // status, bounded idle and a clean recovery packet after each injection.
    for(int position=0;position<3;position++) begin
      check_fault(0,position); // SE1
      check_fault(2,position); // stuck symbol
    end
    check_fault(1,0); // missing EOP
    if(vif.speed!=HS) check_fault(3,0); // SE0-to-K malformed EOP
    `uvm_info("PHY27_CASE","Reset or HS idle and recovery",UVM_LOW)
    check_reset_or_idle();
    phase.drop_objection(this);
  endtask
endclass
class usb_phy_rx_buffer_error_test extends usb_phy_rx_elastic_overflow_test;
  `uvm_component_utils(usb_phy_rx_buffer_error_test)
  function new(string n,uvm_component p); super.new(n,p); endfunction

  task delayed_overflow(int offset_bytes, int length);
    usb_packet p; logic [1:0] bits[$]; int cpb,sync_len,delay_clks;
    cpb=usb_model::clocks_per_bit(vif.speed); sync_len=(vif.speed==HS)?32:8;
    p=packet(8'h00,length);
    // Distinct deterministic byte values make reordering observable.
    foreach(p.data[i]) p.data[i]=byte'((i*73+29)&8'hff);
    usb_model::encode(p,bits);
    delay_clks=(sync_len+8*offset_bytes)*cpb;
    `uvm_info("PHY28_CASE",$sformatf("speed=%0d bytes=%0d stall_after_approx_bytes=%0d",vif.speed,length,offset_bytes),UVM_LOW)
    fault_cg.sample(int'(vif.speed),4,(offset_bytes<2)?0:((offset_bytes<4)?1:2));
    observe_begin();
    fork
      drive_symbols(bits,2083.333333*cpb);
      begin
        repeat(delay_clks) @(negedge vif.clk);
        vif.sie_gate=0;
      end
    join
    repeat(4000) @(negedge vif.clk);
    vif.sie_gate=1; observe_end();
    if(!env.sie.mon.saw_overflow || !env.sie.mon.saw_error)
      `uvm_error("PHY28_STATUS","Expected overflow cause and aggregate RX error")
    if(env.sie.mon.fault_bytes.size()==0 || env.sie.mon.fault_bytes.size()>=p.data.size())
      `uvm_error("PHY28_DROP",$sformatf("Expected nonempty truncated data: sent=%0d observed=%0d",p.data.size(),env.sie.mon.fault_bytes.size()))
    for(int i=0;i<env.sie.mon.fault_bytes.size() && i<p.data.size();i++)
      if(env.sie.mon.fault_bytes[i]!==p.data[i])
        `uvm_error("PHY28_ORDER",$sformatf("byte=%0d expected=%02x actual=%02x",i,p.data[i],env.sie.mon.fault_bytes[i]))
    if(vif.rx_active!==1'b0)
      `uvm_error("PHY28_END","RX remained active after buffer drain")
    clean_recovery();
    if(vif.rx_eb_overflow!==1'b0)
      `uvm_error("PHY28_STALE","Overflow status did not clear for the next packet")
  endtask

  task run_phase(uvm_phase phase);
    int cases=5,offset,length;
    phase.raise_objection(this); initialize();
    if($value$plusargs("BUFFER_CASES=%d",cases)) begin end
    if(cases<1) `uvm_fatal("PHY28_COUNT","BUFFER_CASES must be positive")
    for(int i=0;i<cases;i++) begin
      // Short packets advance FIFO pointers between fault cases.
      for(int k=0;k<5;k++) send_rx(packet(byte'(i+k),3));
      offset=i%5; length=$urandom_range(64,48);
      repeat($urandom_range(7,0)) @(negedge vif.clk);
      delayed_overflow(offset,length);
    end
    // Reuse the working PHY-13 case for overflow and line error together.
    overflow_case(64,1);
    `uvm_info("PHY28_SUMMARY",$sformatf("speed=%0d delayed-stall cases=%0d plus simultaneous line-error case",vif.speed,cases),UVM_LOW)
    phase.drop_objection(this);
  endtask
endclass

class usb_phy_reset_inflight_test extends usb_fault_base;
  `uvm_component_utils(usb_phy_reset_inflight_test)
  function new(string n,uvm_component p); super.new(n,p); endfunction
  task reset_during_tx(int symbol_offset, byte unsigned value=0, int reset_phase=-1);
    int watchdog, cpb;
    cpb=usb_model::clocks_per_bit(vif.speed); vif.diag_mode=1;
    @(negedge vif.clk); vif.sie_data=value; vif.sie_sop=1; vif.sie_eop=1; vif.sie_valid=1;
    watchdog=0;
    do begin @(posedge vif.clk); watchdog++;
      if(watchdog>500000) `uvm_fatal("HANDSHAKE_TIMEOUT","reset preamble not accepted")
    end while (!(vif.sie_clk_en && vif.sie_ready));
    @(negedge vif.clk); vif.sie_valid=0; vif.sie_sop=0; vif.sie_eop=0;
    watchdog=0;
    while(vif.tx_valid!==1'b1) begin @(negedge vif.clk); watchdog++;
      if(watchdog>500000) `uvm_fatal("TX_TIMEOUT","packet did not start")
    end
    repeat(symbol_offset*cpb) @(negedge vif.clk);
    if(reset_phase>=0) while((vif.cycle_count%8)!=reset_phase) @(negedge vif.clk);
    vif.rst_n=0; repeat(10) @(negedge vif.clk);
    if(vif.tx_valid!==1'b0) `uvm_error("RESET_TX","TX enable failed to clear in reset")
    vif.rst_n=1; repeat(80) @(negedge vif.clk);
    configure_speed(int'(vif.speed));
    send_tx(packet(8'h3c));
  endtask
  task run_phase(uvm_phase phase);
    int sync_len;
    phase.raise_objection(this); initialize(); sync_len=(vif.speed==HS)?32:8;
    reset_during_tx(1); reset_during_tx(sync_len+2); reset_during_tx(sync_len+8);
    reset_during_tx(sync_len+8,8'hfc); // sixth trailing one inserts a stuffed bit
    phase.drop_objection(this);
  endtask
endclass

class usb_phy_tx_sie_contract_violation_test extends usb_fault_base;
  `uvm_component_utils(usb_phy_tx_sie_contract_violation_test)
  function new(string n,uvm_component p); super.new(n,p); endfunction

  task one_violation(int kind);
    int guard, before_count;
    vif.diag_mode=1;
    // Start a one-byte packet so a second SOP will stall while it transmits.
    @(negedge vif.clk); vif.sie_data=8'h00; vif.sie_sop=1; vif.sie_eop=1; vif.sie_valid=1;
    guard=0;
    do begin @(posedge vif.clk); guard++;
      if(guard>500000) `uvm_fatal("HANDSHAKE_TIMEOUT","opening byte not accepted")
    end while(!(vif.sie_clk_en && vif.sie_ready));
    @(negedge vif.clk); vif.sie_valid=0; vif.sie_sop=0; vif.sie_eop=0;
    guard=0;
    while(vif.tx_valid!==1'b1) begin @(negedge vif.clk); guard++;
      if(guard>500000) `uvm_fatal("TX_TIMEOUT","opening packet did not start")
    end
    @(negedge vif.clk); vif.sie_valid=1; vif.sie_data=8'h12; vif.sie_sop=1; vif.sie_eop=1;
    guard=0;
    do begin @(posedge vif.clk); guard++;
      if(guard>500000) `uvm_fatal("STALL_TIMEOUT","no enabled stalled edge observed")
    end while(!(vif.sie_clk_en && !vif.sie_ready));
    before_count=vif.sie_violation_count;
    @(negedge vif.clk);
    case(kind)
      0:vif.sie_valid=0;
      1:vif.sie_data=8'h34;
      2:vif.sie_sop=0;
      3:vif.sie_eop=0;
      4:vif.sie_data=8'hxx;
    endcase
    repeat(4) @(negedge vif.clk);
    if(vif.sie_violation_count<=before_count)
      `uvm_error("SIE_MATRIX",$sformatf("violation case %0d was not detected",kind))
    vif.sie_valid=0; vif.sie_sop=0; vif.sie_eop=0; vif.sie_data=0;
    repeat(100*usb_model::clocks_per_bit(vif.speed)+100) @(negedge vif.clk);
    if(vif.tx_valid!==0) `uvm_error("SIE_HANG","TX remains active after violated handshake")
    vif.rst_n=0; repeat(20) @(negedge vif.clk); vif.rst_n=1;
    repeat(40) @(negedge vif.clk); configure_speed(int'(vif.speed)); send_tx(packet(8'h5a));
  endtask

  task push_raw(byte unsigned value,bit sop,bit eop);
    int guard=0;
    @(negedge vif.clk); vif.sie_valid=1; vif.sie_data=value; vif.sie_sop=sop; vif.sie_eop=eop;
    do begin @(posedge vif.clk); guard++;
      if(guard>500000) `uvm_fatal("DOUBLE_SOP_TIMEOUT","raw SIE byte was not acknowledged")
    end while(!(vif.sie_clk_en && vif.sie_ready));
  endtask

  task check_no_sop();

    bit saw_tx; int cpb;
     vif.diag_mode=1;
    cpb=usb_model::clocks_per_bit(vif.speed); saw_tx=0;
    fork
      begin
        int guard=0;
        @(negedge vif.clk); vif.sie_valid=1; vif.sie_data=8'h33; vif.sie_sop=0; vif.sie_eop=0;
        do begin @(posedge vif.clk); guard++;
          if(guard>500000) `uvm_fatal("NON_SOP_TIMEOUT","non-SOP byte was not acknowledged")
        end while(!(vif.sie_clk_en && vif.sie_ready));
        @(negedge vif.clk); vif.sie_valid=0;
      end
      begin
        repeat(40*cpb+100) begin
          @(negedge vif.clk); if(vif.tx_valid===1'b1) saw_tx=1;
        end
      end
    join
    if(saw_tx) `uvm_error("NON_SOP","non-SOP idle head generated a packet")
    vif.diag_mode=0; send_tx(packet(8'ha5));
    
  endtask

  task check_underrun();

    logic [1:0] samples[$], symbols[$]; bit observed_underrun,finished;
    int cpb, guard, expected_len, eop_start;
     vif.diag_mode=1;
    cpb=usb_model::clocks_per_bit(vif.speed); observed_underrun=0; finished=0;
    fork
      begin
        guard=0;
        while(vif.tx_valid!==1'b1) begin @(negedge vif.clk); guard++;
          if(guard>500000) `uvm_fatal("UNDERRUN_TIMEOUT","TX did not start")
        end
        while(vif.tx_valid===1'b1) begin
          samples.push_back({vif.dp,vif.dm}); @(negedge vif.clk);
          if(samples.size()>500000) `uvm_fatal("UNDERRUN_TIMEOUT","TX failed to end")
        end
        finished=1;
      end
      begin
        @(negedge vif.clk); vif.sie_valid=1; vif.sie_data=0; vif.sie_sop=1; vif.sie_eop=0;
        begin
          int accept_guard=0;
          do begin @(posedge vif.clk); accept_guard++;
            if(accept_guard>500000) `uvm_fatal("UNDERRUN_TIMEOUT","initial byte was not accepted")
          end while(!(vif.sie_clk_en && vif.sie_ready));
        end
        @(negedge vif.clk); vif.sie_valid=0; vif.sie_sop=0;
      end
      begin
        while(!finished) begin @(posedge vif.clk); if(vif.tx_underrun) observed_underrun=1; end
      end
    join
    if(!observed_underrun) `uvm_error("UNDERRUN","internal underrun pulse was not observed")
    if(samples.size()%cpb) `uvm_error("UNDERRUN_WIDTH","partial symbol in abort frame")
    for(int i=0;i+cpb<=samples.size();i+=cpb) begin
      for(int k=1;k<cpb;k++) if(samples[i+k]!==samples[i])
        `uvm_error("UNDERRUN_SYMBOL","symbol changed within bit time")
      symbols.push_back(samples[i]);
    end
    expected_len=(vif.speed==HS)?48:27;
    if(symbols.size()!=expected_len)
      `uvm_error("UNDERRUN_LENGTH",$sformatf("got %0d symbols expected %0d",symbols.size(),expected_len))
    else if(vif.speed==HS) begin
      eop_start=symbols.size()-8;
      if(symbols[eop_start]===symbols[eop_start-1]) `uvm_error("UNDERRUN_HS_EOP","no initial EOP transition")
      for(int i=eop_start+1;i<symbols.size();i++)
        if(symbols[i]!==symbols[eop_start]) `uvm_error("UNDERRUN_HS_EOP","HS EOP not held")
    end else begin
      eop_start=symbols.size()-3;
      if(symbols[eop_start]!==2'b00 || symbols[eop_start+1]!==2'b00 ||
         symbols[eop_start+2]!==usb_model::symbol(vif.speed,1))
        `uvm_error("UNDERRUN_EOP","invalid LS/FS EOP after abort")
      for(int i=eop_start-8;i<eop_start;i++)
        if(symbols[i]!==symbols[eop_start-9]) `uvm_error("UNDERRUN_ABORT","expected eight unstuffed ones")
    end
    repeat(100) @(negedge vif.clk); vif.diag_mode=0; send_tx(packet(8'h5a));
    
  endtask

  task check_unexpected_sop();

    bit done; int underruns,cpb;
     cpb=usb_model::clocks_per_bit(vif.speed);
    vif.diag_mode=1; done=0; underruns=0;
    fork
      begin while(!done) begin @(posedge vif.clk); if(vif.tx_underrun) underruns++; end end
    join_none
    push_raw(8'h00,1,0); // first packet intentionally lacks EOP
    push_raw(8'h55,1,1); // a new SOP interrupts the preceding packet
    @(negedge vif.clk); vif.sie_valid=0; vif.sie_sop=0; vif.sie_eop=0;
    repeat(150*cpb+100) @(negedge vif.clk); done=1;
    if(underruns<1) `uvm_error("DOUBLE_SOP","missing underrun when a new SOP cuts short the packet")
    if(vif.tx_valid!==0) `uvm_error("DOUBLE_SOP","TX remained active beyond watchdog")
    vif.diag_mode=0; send_tx(packet(8'h5a)); 
  endtask

  task characterize_ready_dependent();

    int transfers=0; bit saw_unknown=0;
     vif.diag_mode=1;
    // Illegal source intentionally waits for ready before asserting valid.
    // The architecture warns that this may deadlock; it does not mandate a
    // particular DUT response. Record the outcome and verify reset recovery.
    @(negedge vif.clk); vif.sie_data=8'h55; vif.sie_sop=1; vif.sie_eop=1;
    repeat(400) begin
      @(negedge vif.clk);
      if($isunknown(vif.sie_ready)) begin saw_unknown=1; vif.sie_valid=0; end
      else vif.sie_valid=vif.sie_ready;
      @(posedge vif.clk); if(vif.sie_clk_en && vif.sie_valid && vif.sie_ready) transfers++;
    end
    `uvm_info("READY_DEPENDENT",$sformatf("out-of-contract response: transfers=%0d ready_unknown=%0b",transfers,saw_unknown),UVM_LOW)
    @(negedge vif.clk); vif.sie_valid=0; vif.sie_sop=0; vif.sie_eop=0;
    vif.rst_n=0; repeat(20) @(negedge vif.clk); vif.rst_n=1;
    repeat(40) @(negedge vif.clk); configure_speed(int'(vif.speed));
    send_tx(packet(8'h5a)); 
  endtask

task characterize_held_valid();

    int transfers;
    int guard;
    int cpb;

    // Keep diagnostic mode enabled during intentional
    // SIE contract-violation stimulus.
    vif.diag_mode = 1'b1;

    cpb       = usb_model::clocks_per_bit(vif.speed);
    transfers = 0;
    guard     = 0;

    // Present one SIE transaction.
    @(negedge vif.clk);

    vif.sie_valid = 1'b1;
    vif.sie_data  = 8'h55;
    vif.sie_sop   = 1'b1;
    vif.sie_eop   = 1'b1;

    // Wait for the first enabled handshake.
    do begin
        @(posedge vif.clk);

        guard++;

        if (guard > 500000)
            `uvm_fatal(
                "HELD_VALID_TIMEOUT",
                "First packet was not accepted"
            )

    end while (!(vif.sie_clk_en && vif.sie_ready));

    // Intentionally hold VALID after the first handshake.
    // Additional handshakes are counted for characterization.
    repeat (32) begin

        @(posedge vif.clk);

        if (vif.sie_clk_en && vif.sie_ready)
            transfers++;

    end

    // End the intentional diagnostic stimulus.
    @(negedge vif.clk);

    vif.sie_valid = 1'b0;
    vif.sie_data  = 8'h00;
    vif.sie_sop   = 1'b0;
    vif.sie_eop   = 1'b0;

    // Allow the TX path to finish.
    repeat (150 * cpb + 100)
        @(negedge vif.clk);

    if (vif.tx_valid !== 1'b0) begin
        `uvm_error(
            "HELD_VALID_HANG",
            "TX did not return to idle"
        )
    end

    `uvm_info(
        "HELD_VALID",
        $sformatf(
            "Extra enabled handshakes while VALID held = %0d",
            transfers
        ),
        UVM_LOW
    )

    // IMPORTANT:
    // The intentional violation may have left a pending
    // transaction in the assertion monitor.
    //
    // Keep diag_mode enabled while reset clears that state.
    vif.rst_n = 1'b0;

    repeat (20)
        @(negedge vif.clk);

    vif.rst_n = 1'b1;

    // Allow the PHY to recover after reset.
    repeat (40)
        @(negedge vif.clk);

    configure_speed(int'(vif.speed));

    // Re-enable normal assertions only after reset recovery.
    vif.diag_mode = 1'b0;

    // Verify that normal TX traffic works after recovery.
    send_tx(packet(8'h5a));

endtask


  task run_phase(uvm_phase phase);
    phase.raise_objection(this); initialize();
    // 0=drop valid, 1=data change, 2=SOP change, 3=EOP change,
    // 4=X data while stalled. The existing SIE monitor counts violations.
    for(int kind=0;kind<5;kind++) begin
      `uvm_info("PHY33_STALL",$sformatf("Stall-violation kind=%0d",kind),UVM_LOW)
      one_violation(kind);
    end
    `uvm_info("PHY33_CASE","Idle non-SOP and unexpected SOP",UVM_LOW)
    check_no_sop(); check_unexpected_sop();
    `uvm_info("PHY33_CASE","Missing EOP / next-byte underrun",UVM_LOW)
    check_underrun();
    `uvm_info("PHY33_CASE","Ready-dependent valid and valid held after EOP",UVM_LOW)
    characterize_ready_dependent(); characterize_held_valid();
    phase.drop_objection(this);
  endtask
endclass

class usb_phy_rx_random_fault_recovery_test extends usb_fault_base;
  `uvm_component_utils(usb_phy_rx_random_fault_recovery_test)
  function new(string n,uvm_component p); super.new(n,p); endfunction

  task run_fault(int kind, int position, int length);
    usb_packet p; logic [1:0] bits[$], previous, held;
    int sync_len,eop_len,index,ones,choice,candidates[$],coverage_kind;
    sync_len=(vif.speed==HS)?32:8;
    eop_len=(vif.speed==HS)?8:3;
    bits.delete(); coverage_kind=-1;
    if(kind==0) begin
      // Five alternating symbols followed by SE0: qualified broken SYNC.
      for(int i=0;i<5;i++) bits.push_back(usb_model::symbol(vif.speed,(i%2)!=0));
      bits.push_back(2'b00); coverage_kind=0;
    end else begin
      p=packet((kind==2)?8'hff:8'h00,length);
      usb_model::encode(p,bits);
      case(position)
        0:index=sync_len+4;
        1:index=sync_len+(length*4);
        default:index=sync_len+(length*8)-8;
      endcase
      case(kind)
        1:begin bits[index]=2'b11; coverage_kind=1; end // SE1
        2:begin // remove a stuffed-zero transition
          ones=1; previous=bits[sync_len-1]; candidates.delete();
          for(int i=sync_len;i<bits.size()-eop_len;i++) begin
            if(ones==6) begin
              if(bits[i]===previous) `uvm_fatal("PHY18_SETUP","Missing nominal stuffed transition")
              candidates.push_back(i); ones=0; previous=bits[i];
            end else begin
              if(bits[i]===previous) ones++; else ones=0;
              previous=bits[i];
            end
          end
          if(candidates.size()<3) `uvm_fatal("PHY18_SETUP","Insufficient stuff positions")
          case(position)
            0:choice=candidates[0];
            1:choice=candidates[candidates.size()/2];
            default:choice=candidates[candidates.size()-1];
          endcase
          bits[choice]=bits[choice-1]; coverage_kind=2;
        end
        3:repeat(eop_len) void'(bits.pop_back()); // missing EOP
        4:begin bits.delete(index); coverage_kind=3; end // partial byte
        5:bits[bits.size()-1]=usb_model::symbol(vif.speed,0); // LS/FS bad EOP
        6:begin // stuck differential symbol
          held=bits[index-1];
          for(int i=index;i<index+20 && i<bits.size()-eop_len;i++) bits[i]=held;
        end
        default:`uvm_fatal("PHY18_SETUP","Invalid fault kind")
      endcase
    end
    `uvm_info("PHY18_CASE",$sformatf("speed=%0d fault=%0d position=%0d bytes=%0d",vif.speed,kind,position,length),UVM_LOW)
    if(coverage_kind>=0) fault_cg.sample(int'(vif.speed),coverage_kind,position);
    observe_begin();
    drive_symbols(bits,2083.333333*usb_model::clocks_per_bit(vif.speed));
    // Missing EOP can require a speed-dependent idle interval to finish
    // abort/drain. Match the directed missing-EOP test's additional 60 bit
    // times before switching off fault observation and sending recovery.
    if(kind==3) begin
      `uvm_info("PHY18_IDLE_WAIT", $sformatf("Missing EOP: waiting 60 bit times at speed=%0d before recovery", vif.speed), UVM_LOW)
      repeat(60*usb_model::clocks_per_bit(vif.speed)) @(negedge vif.clk);
    end
    observe_end();
    if(vif.rx_active!==1'b0 || env.sie.mon.fault_active_rises>1)
      `uvm_error("PHY18_GHOST","Fault produced extra RX activity or did not return to idle")
    if(kind==0 && (!env.sie.mon.saw_sync || env.sie.mon.fault_bytes.size()!=0))
      `uvm_error("PHY18_SYNC","Broken SYNC did not report sync error or generated bytes")
    if((kind==1 || kind==5) && !env.sie.mon.saw_line && !env.sie.mon.saw_error)
      `uvm_error("PHY18_LINE","Expected line or aggregate error missing")
    if((kind==2 || kind==6) && vif.speed!=HS && !env.sie.mon.saw_stuff && !env.sie.mon.saw_error)
      `uvm_error("PHY18_STUFF","Expected LS/FS stuff error missing")
    if(kind==2 && vif.speed==HS && !env.sie.mon.saw_active)
      `uvm_error("PHY18_HS_EOP","HS early-EOP fault did not produce RX activity")
    if(kind==4 && !env.sie.mon.saw_align)
      `uvm_error("PHY18_ALIGN","Partial-byte fault did not report alignment status")
    // No specific error flag is required for missing EOP or HS stuck run;
    // next clean packet is always expected and checked by the scoreboard.
    clean_recovery();
  endtask

  task run_phase(uvm_phase phase);
    int n=20,kind,position,length,choice; int hits[3][7];
    phase.raise_objection(this); initialize();
    if($value$plusargs("FAULTS=%d",n)) begin end
    if(n<1) `uvm_fatal("PHY18_COUNT","FAULTS must be positive")
    foreach(hits[i,j]) hits[i][j]=0;
    // The device capability is fixed per run. Run separate USB_SPEED
    // configurations; initialize() negotiates HS for an HS-capable device.
    choice=int'(vif.speed);
    repeat(n) begin
      if(vif.speed !== speed_t'(choice))
        `uvm_fatal("PHY18_CAPABILITY", "Device speed capability changed during the run")
      if(vif.phy_speed !== speed_t'(choice))
        `uvm_fatal("PHY18_OPERATING_SPEED", $sformatf("Expected operating speed %0d, observed %0d", choice, vif.phy_speed))
      kind=$urandom_range(6,0);
      if(choice==2 && kind==5) kind=6; // LS/FS SE0-to-K is not an HS EOP.
      position=$urandom_range(2,0); length=$urandom_range(24,8);
      hits[choice][kind]++;
      run_fault(kind,position,length);
    end
    for(int kind=0;kind<7;kind++)
      `uvm_info("PHY18_COVER",$sformatf("speed=%0d fault=%0d cases=%0d",choice,kind,hits[choice][kind]),UVM_LOW)
    phase.drop_objection(this);
  endtask
endclass

class usb_phy_elastic_random_stress_test extends usb_fault_base;
  `uvm_component_utils(usb_phy_elastic_random_stress_test)
  function new(string n,uvm_component p); super.new(n,p); endfunction

  task select_idle_speed(int speed);
    if(vif.tx_valid!==1'b0 || vif.rx_active!==1'b0)
      `uvm_error("PHY20_SPEED","Speed changed while a path was active")
    if(vif.speed != speed_t'(speed) || vif.phy_speed != speed_t'(speed)) configure_speed(speed);
  endtask

  task normal_flow(int offset, int delay_clks, int hold_clks, int length, int pattern);
    usb_packet p; int before_n;
    while((vif.cycle_count%8)!=offset) @(negedge vif.clk);
    p=usb_packet_builder::data0(vif.speed,length,pattern);
    before_n=env.scb.rx_observed.size();
    `uvm_info("PHY20_FLOW",$sformatf("speed=%0d payload=%0d phase=%0d stall_delay=%0d stall=%0d",vif.speed,length,offset,delay_clks,hold_clks),UVM_MEDIUM)
    fork
      send_rx(p);
      begin
        repeat(delay_clks) @(negedge vif.clk);
        vif.sie_gate=0;
        repeat(hold_clks) @(negedge vif.clk);
        vif.sie_gate=1;
      end
    join
    if(env.scb.rx_observed.size()!=before_n+1)
      `uvm_error("PHY20_MISSING","Expected nominal RX packet was not observed")
  endtask

  task forced_overflow(int length);
    usb_packet p; logic [1:0] bits[$];
    // Deliberately overlong negative stimulus forces the default buffer full
    // even at LS. This is not classified as a legal LS protocol packet.
    p=packet(8'h00,length); usb_model::encode(p,bits);
    fault_cg.sample(int'(vif.speed),4,1);
    observe_begin(); @(negedge vif.clk); vif.sie_gate=0;
    drive_symbols(bits,2083.333333*usb_model::clocks_per_bit(vif.speed));
    repeat(4000) @(negedge vif.clk); vif.sie_gate=1; observe_end();
    if(!env.sie.mon.saw_overflow || !env.sie.mon.saw_error)
      `uvm_error("PHY20_OVERFLOW","Expected overflow cause and aggregate RxError")
    if(env.sie.mon.fault_bytes.size()==0 || env.sie.mon.fault_bytes.size()>=p.data.size())
      `uvm_error("PHY20_DROP",$sformatf("Expected a nonempty truncated packet; source=%0d received=%0d",p.data.size(),env.sie.mon.fault_bytes.size()))
    for(int i=0;i<env.sie.mon.fault_bytes.size() && i<p.data.size();i++)
      if(env.sie.mon.fault_bytes[i]!==p.data[i])
        `uvm_error("PHY20_ORDER",$sformatf("byte=%0d expected=%02x actual=%02x",i,p.data[i],env.sie.mon.fault_bytes[i]))
    if(vif.rx_active!==1'b0) `uvm_error("PHY20_END","RX remained active after overflow drain")
    clean_recovery();
    if(vif.rx_eb_overflow!==1'b0) `uvm_error("PHY20_STALE","Overflow flag did not clear for next packet")
  endtask

  task run_phase(uvm_phase phase);
    int n=20,choice,offset,delay_clks,hold_clks,length,pattern;
    int normal_hits[3],overflow_hits[3];
    phase.raise_objection(this); initialize();
    if($value$plusargs("PACKETS=%d",n)) begin end
    if(n<1) `uvm_fatal("PHY20_COUNT","PACKETS must be positive")
    foreach(normal_hits[i]) normal_hits[i]=0;
    foreach(overflow_hits[i]) overflow_hits[i]=0;
    // Cover an overflow and normal recovery at each speed at least once.
    for(int speed=0;speed<3;speed++) begin
      select_idle_speed(speed);
      for(int k=0;k<4;k++) send_rx(packet(byte'(k),3));
      forced_overflow($urandom_range(64,32)); overflow_hits[speed]++;
    end
    repeat(n) begin
      choice=$urandom_range(2,0); select_idle_speed(choice);
      if($urandom_range(3,0)==0) begin
        forced_overflow($urandom_range(64,32)); overflow_hits[choice]++;
      end else begin
        offset=$urandom_range(7,0); delay_clks=$urandom_range(100,20);
        hold_clks=$urandom_range(40,8);
        length=(choice==0)?$urandom_range(8,1):$urandom_range(32,1);
        pattern=$urandom_range(4,0);
        normal_flow(offset,delay_clks,hold_clks,length,pattern); normal_hits[choice]++;
      end
    end
    for(int speed=0;speed<3;speed++)
      `uvm_info("PHY20_COUNT",$sformatf("speed=%0d normal=%0d overflow=%0d",speed,normal_hits[speed],overflow_hits[speed]),UVM_LOW)
    phase.drop_objection(this);
  endtask
endclass

class usb_phy_mixed_path_random_regression_test extends usb_fault_base;
  `uvm_component_utils(usb_phy_mixed_path_random_regression_test)
  function new(string n,uvm_component p); super.new(n,p); endfunction

  task inject_rx_fault();
    usb_packet p; logic [1:0] bits[$]; int index;
    p=packet(8'h00,8); usb_model::encode(p,bits);
    index=((vif.speed==HS)?32:8)+20; bits[index]=2'b11;
    observe_begin(); drive_symbols(bits,2083.333333*usb_model::clocks_per_bit(vif.speed)); observe_end();
    if(!env.sie.mon.saw_line && !env.sie.mon.saw_error)
      `uvm_error("PHY21_LINE","Injected SE1 did not report a line or aggregate error")
    if(vif.rx_active!==1'b0 || env.sie.mon.fault_active_rises>1)
      `uvm_error("PHY21_GHOST","Faulted RX did not return cleanly to idle")
    // Demonstrate fault isolation and recovery in both paths.
    send_tx(packet(8'h55,3)); clean_recovery();
  endtask

  task reset_tx_inflight();
    int guard,cpb;
    cpb=usb_model::clocks_per_bit(vif.speed); vif.diag_mode=1;
    @(negedge vif.clk); vif.sie_data=8'h00; vif.sie_sop=1; vif.sie_eop=1; vif.sie_valid=1;
    guard=0;
    do begin
      @(posedge vif.clk); guard++;
      if(guard>500000) `uvm_fatal("PHY21_TX_TIMEOUT","Reset packet was not accepted")
    end while(!(vif.sie_clk_en && vif.sie_ready));
    @(negedge vif.clk); vif.sie_valid=0; vif.sie_sop=0; vif.sie_eop=0;
    guard=0;
    while(vif.tx_valid!==1'b1) begin
      @(negedge vif.clk); guard++;
      if(guard>500000) `uvm_fatal("PHY21_TX_TIMEOUT","TX did not start")
    end
    repeat(2*cpb) @(negedge vif.clk);
    vif.rst_n=0; repeat(20) @(negedge vif.clk);
    if(vif.tx_valid!==1'b0) `uvm_error("PHY21_RESET_TX","TX did not release during reset")
    vif.rst_n=1; repeat(80) @(negedge vif.clk);
    configure_speed(int'(vif.speed));
    send_tx(packet(8'h3c,2));
  endtask

  task reset_rx_inflight();
    usb_packet p; logic [1:0] bits[$],idle; int cpb,sync_len;
    cpb=usb_model::clocks_per_bit(vif.speed); sync_len=(vif.speed==HS)?32:8;
    idle=(vif.speed==HS)?2'b00:usb_model::symbol(vif.speed,1);
    p=packet(8'h55,8); usb_model::encode(p,bits); vif.diag_mode=1;
    @(negedge vif.clk);
    for(int i=0;i<sync_len+24 && i<bits.size();i++) begin
      {vif.analog_dp,vif.analog_dm}=bits[i];
      repeat(cpb) @(negedge vif.clk);
    end
    vif.rst_n=0; {vif.analog_dp,vif.analog_dm}=idle;
    repeat(20) @(negedge vif.clk); vif.rst_n=1;
    repeat(4000) @(negedge vif.clk); vif.diag_mode=0;
    if(vif.rx_active!==1'b0 || vif.rx_valid!==1'b0)
      `uvm_error("PHY21_RESET_RX","RX remained active after reset and idle")
    configure_speed(int'(vif.speed));
    clean_recovery();
  endtask

  task run_phase(uvm_phase phase);
    int n=30,choice,operation,length,pattern; int hits[3][5]; usb_packet p;
    phase.raise_objection(this); initialize();
    if($value$plusargs("PACKETS=%d",n)) begin end
    if(n<1) `uvm_fatal("PHY21_COUNT","PACKETS must be positive")
    foreach(hits[i,j]) hits[i][j]=0;
    // Capability is fixed for the entire run. Exercise LS, FS and HS in
    // separate +USB_SPEED runs; initialize() performs HS negotiation.
    choice=int'(vif.speed);
    repeat(n) begin
      if(vif.speed !== speed_t'(choice))
        `uvm_fatal("PHY21_CAPABILITY", "Device speed capability changed during the run")
      if(vif.phy_speed !== speed_t'(choice))
        `uvm_fatal("PHY21_OPERATING_SPEED", $sformatf("Expected operating speed %0d, observed %0d", choice, vif.phy_speed))
      operation=$urandom_range(4,0); hits[choice][operation]++;
      length=(choice==0)?$urandom_range(8,1):$urandom_range(32,1);
      pattern=$urandom_range(4,0);
      `uvm_info("PHY21_CASE",$sformatf("speed=%0d operation=%0d length=%0d",choice,operation,length),UVM_MEDIUM)
      case(operation)
        0:begin p=usb_packet_builder::data0(vif.speed,length,pattern); send_tx(p); end
        1:begin p=usb_packet_builder::data0(vif.speed,length,pattern); send_rx(p); end
        2:inject_rx_fault();
        3:reset_tx_inflight();
        4:reset_rx_inflight();
      endcase
    end
    for(int op=0;op<5;op++) begin
      `uvm_info("PHY21_COUNT",$sformatf("speed=%0d operation=%0d count=%0d",choice,op,hits[choice][op]),UVM_LOW)
      if(n>=200 && hits[choice][op]==0)
        `uvm_error("PHY21_COVER",$sformatf("No cases for speed=%0d operation=%0d",choice,op))
    end
    phase.drop_objection(this);
  endtask
endclass

// Device-control test classes.
// REQ-031: HS-capable device reset/chirp and fallback checks.
class usb_phy_hs_reset_chirp_gap_test extends usb_fault_base;
  `uvm_component_utils(usb_phy_hs_reset_chirp_gap_test)

  function new(string n, uvm_component p);
    super.new(n,p);
  endfunction

  // kind: 0=no hub response, 1=incomplete K-J-K,
  // 2=six short states, 3=wrong order, 4=late valid sequence.
  task invalid_hub_case(int kind);
    int guard, k_cycles, nstates;
    bit saw_bus_reset, bus_idle_bad;
    usb_packet p;

    `uvm_info("CHIRP_GAP_CASE",$sformatf("invalid hub case=%0d",kind),UVM_LOW)
    bus_idle_bad=0;
    vif.diag_mode=1;
    env.sie.mon.fault_mode=1;
    @(negedge vif.clk);
    vif.rst_n=0; vif.connect_en=0; vif.hs_squelch=1;
    {vif.analog_dp,vif.analog_dm}=2'b10;
    repeat(24) begin
      @(negedge vif.clk);
      if(vif.bus_idle !== 1'b0) bus_idle_bad=1;
    end
    vif.rst_n=1; vif.connect_en=1;
    repeat(120) @(negedge vif.clk);
    if (vif.phy_speed !== FS || vif.pu_en !== 1'b1 || vif.hs_term_en !== 1'b0)
      `uvm_error("CHIRP_GAP_ATTACH","HS-capable device did not initially attach at FS")

    // Start reset at the FS receiver. A short 1 us SE0 must not
    // produce a qualified device chirp.
    @(negedge vif.clk); {vif.analog_dp,vif.analog_dm}=2'b00;
    saw_bus_reset=0;
    for(int i=0;i<480;i++) begin
      @(negedge vif.clk);
      if(vif.chirp_k_en === 1'b1)
        `uvm_error("CHIRP_GAP_EARLY","Device chirp started during the first 1 us of SE0")
      if(vif.rx_bus_reset === 1'b1) saw_bus_reset=1;
      if(vif.bus_idle !== 1'b0) bus_idle_bad=1;
    end
    guard=0;
    while(vif.chirp_k_en !== 1'b1 && guard<480*20) begin
      @(negedge vif.clk); guard++;
      if(vif.rx_bus_reset === 1'b1) saw_bus_reset=1;
      if(vif.bus_idle !== 1'b0) bus_idle_bad=1;
    end
    if(vif.chirp_k_en !== 1'b1)
      `uvm_fatal("CHIRP_GAP_START","Qualified SE0 did not start device chirp")

    k_cycles=0;
    while(vif.chirp_k_en === 1'b1 && k_cycles<480*7100) begin
      @(negedge vif.clk); k_cycles++;
      if(vif.rx_bus_reset === 1'b1) saw_bus_reset=1;
      if(vif.bus_idle !== 1'b0) bus_idle_bad=1;
      // Allow registered outputs to settle at chirp entry.
      if(k_cycles>8 && vif.chirp_k_en === 1'b1 &&
         (vif.tx_valid !== 1'b1 || {vif.dp,vif.dm} !== 2'b01))
        `uvm_error("CHIRP_GAP_DRIVE",$sformatf("Device K expected valid=1 dpdm=01, got valid=%b dpdm=%b",vif.tx_valid,{vif.dp,vif.dm}))
    end
    if(vif.chirp_k_en !== 1'b0)
      `uvm_fatal("CHIRP_GAP_END","Device chirp did not stop within timeout")
    if(k_cycles < 480*1000)
      `uvm_error("CHIRP_GAP_DURATION",$sformatf("Device K shorter than 1 ms: %0d PHY clocks",k_cycles))
    if(!saw_bus_reset)
      `uvm_error("CHIRP_GAP_RESET","rx_bus_reset was not observed during reset/chirp")
    `uvm_info("CHIRP_GAP_DEVICE",$sformatf("kind=%0d K clocks=%0d reset_seen=%0b",kind,k_cycles,saw_bus_reset),UVM_LOW)

    {vif.analog_dp,vif.analog_dm}=2'b00;
    repeat(480*5) begin
      @(negedge vif.clk);
      if(vif.bus_idle !== 1'b0) bus_idle_bad=1;
    end
    if(kind==4) begin
      // Wait until the device has timed out to FS, then drive a full
      // K-J-K-J-K-J sequence without applying a new USB reset.
      {vif.analog_dp,vif.analog_dm}=2'b10;
      repeat(480*2100) @(negedge vif.clk);
      if(vif.phy_speed !== FS || vif.hs_term_en !== 1'b0 || vif.pu_en !== 1'b1)
        `uvm_error("CHIRP_GAP_LATE_SETUP","Expected FS fallback before the late hub response")
      `uvm_info("CHIRP_GAP_LATE","Driving complete hub chirp after FS fallback",UVM_LOW)
    end
    nstates=(kind==1)?3:((kind==2 || kind==3 || kind==4)?6:0);
    if(nstates>0) vif.hs_squelch=0;
    for(int i=0;i<nstates;i++) begin
      if(kind==3) begin
        // K J J K J J: fewer than three complete K-J pairs,
        // including after the final return to J.
        case(i)
          0,3: {vif.analog_dp,vif.analog_dm}=2'b01;
          default: {vif.analog_dp,vif.analog_dm}=2'b10;
        endcase
      end else begin
        {vif.analog_dp,vif.analog_dm}=(i%2==0)?2'b01:2'b10;
      end
      if(kind==2) begin
        repeat(480) begin
          @(negedge vif.clk);
          if(vif.rx_bus_reset === 1'b1 && vif.bus_idle !== 1'b0) bus_idle_bad=1;
        end
      end else begin
        repeat(480*40) begin
          @(negedge vif.clk);
          if(vif.rx_bus_reset === 1'b1 && vif.bus_idle !== 1'b0) bus_idle_bad=1;
        end
      end
      if(vif.phy_speed === HS || vif.hs_term_en === 1'b1)
        `uvm_error("CHIRP_GAP_ACCEPT",$sformatf("Invalid sequence kind=%0d entered HS at state=%0d",kind,i))
    end
    vif.hs_squelch=1;
    {vif.analog_dp,vif.analog_dm}=2'b10;
    repeat(480*2100) @(negedge vif.clk);
    if(vif.phy_speed !== FS || vif.hs_term_en !== 1'b0 || vif.pu_en !== 1'b1)
      `uvm_error("CHIRP_GAP_FALLBACK",$sformatf("kind=%0d speed=%0d pu=%b hs_term=%b",kind,vif.phy_speed,vif.pu_en,vif.hs_term_en))
    if(vif.rx_bus_reset !== 1'b0)
      `uvm_error("CHIRP_GAP_RESET_CLEAR","Bus reset remained asserted after fallback")
    if(bus_idle_bad)
      `uvm_error("BUS_IDLE_RESET_CHIRP",$sformatf("kind=%0d bus_idle was high or unknown during reset/chirp",kind))
    `uvm_info("BUS_IDLE_RESET_CHIRP",$sformatf("kind=%0d bus_idle violation=%0b",kind,bus_idle_bad),UVM_LOW)
    vif.diag_mode=0;
    env.sie.mon.fault_mode=0;
    // The capability remains HS, but the actual fallback speed is FS.
    p=packet(8'h5a,3); p.speed=FS;
    send_rx(p);
  endtask

  // HS idle reversion followed by SE0 (reset) or FS J (suspend).
  task check_hs_revert(bit reset_case);
    int idle_clocks, sample_clocks, guard;
    usb_packet p;

    configure_speed(2); // Reset and use the existing legal FS-to-HS chirp.
    if(vif.phy_speed !== HS || vif.hs_term_en !== 1'b1)
      `uvm_fatal("HS_REVERT_SETUP","Could not establish HS before idle test")
    vif.diag_mode=1; env.sie.mon.fault_mode=1;
    @(negedge vif.clk);
    {vif.analog_dp,vif.analog_dm}=2'b00;
    vif.hs_squelch=0; // Explicit activity resets the HS idle counter.
    repeat(32) @(negedge vif.clk);
    vif.hs_squelch=1;
    idle_clocks=0;
    while(vif.hs_term_en === 1'b1 && idle_clocks<480*3200) begin
      @(negedge vif.clk); idle_clocks++;
    end
    if(vif.hs_term_en !== 1'b0)
      `uvm_fatal("HS_REVERT_TIMEOUT","HS termination did not turn off after idle")
    if(idle_clocks<480*3000 || idle_clocks>480*3125)
      `uvm_error("HS_REVERT_TIMING",$sformatf("HS idle to termination release: %0d clocks; expected 3.000 to 3.125 ms at 480 MHz",idle_clocks))
    if(vif.pu_en !== 1'b1)
      `uvm_error("HS_REVERT_PULLUP","FS pull-up control was not enabled during revert")
    `uvm_info("HS_REVERT_CASE",$sformatf("case=%s idle_clocks=%0d",reset_case?"SE0_RESET":"J_SUSPEND",idle_clocks),UVM_LOW)

    // Establish the line state immediately after reversion; the controller
    // samples it after its HS-to-FS sample interval.
    {vif.analog_dp,vif.analog_dm}=reset_case?2'b00:2'b10;
    sample_clocks=0;
    if(reset_case) begin
      while(vif.chirp_k_en !== 1'b1 && sample_clocks<480*900) begin
        @(negedge vif.clk); sample_clocks++;
      end
      if(vif.chirp_k_en !== 1'b1)
        `uvm_fatal("HS_REVERT_RESET","SE0 after HS revert did not start device Chirp K")
      repeat(32) @(negedge vif.clk);
      if(vif.rx_bus_reset !== 1'b1 || vif.suspended !== 1'b0)
        `uvm_error("HS_REVERT_RESET_STATUS",$sformatf("reset=%b suspended=%b",vif.rx_bus_reset,vif.suspended))
    end else begin
      while(vif.suspended !== 1'b1 && sample_clocks<480*900) begin
        @(negedge vif.clk); sample_clocks++;
      end
      if(vif.suspended !== 1'b1)
        `uvm_fatal("HS_REVERT_SUSPEND","J after HS revert did not enter suspend")
      if(vif.chirp_k_en !== 1'b0 || vif.hs_term_en !== 1'b0 || vif.pu_en !== 1'b1)
        `uvm_error("HS_REVERT_SUSPEND_STATUS",$sformatf("chirp=%b hs_term=%b pullup=%b",vif.chirp_k_en,vif.hs_term_en,vif.pu_en))
    end
    if(sample_clocks<480*100 || sample_clocks>480*875)
      `uvm_error("HS_REVERT_SAMPLE",$sformatf("case=%0d sample latency=%0d clocks; expected 100 to 875 us at 480 MHz",reset_case,sample_clocks))
    `uvm_info("HS_REVERT_RESULT",$sformatf("case=%s sample_clocks=%0d",reset_case?"SE0_RESET":"J_SUSPEND",sample_clocks),UVM_LOW)

    if(reset_case) begin
      // Finish device chirp, then the hub provides a valid HS handshake.
      guard=0;
      while(vif.chirp_k_en === 1'b1 && guard<480*7100) begin
        @(negedge vif.clk); guard++;
      end
      if(vif.chirp_k_en !== 1'b0)
        `uvm_fatal("HS_REVERT_CHIRP_END","Device Chirp K did not stop")
      {vif.analog_dp,vif.analog_dm}=2'b00;
      repeat(480*5) @(negedge vif.clk);
      vif.hs_squelch=0;
      for(int i=0;i<6;i++) begin
        {vif.analog_dp,vif.analog_dm}=(i%2==0)?2'b01:2'b10;
        repeat(480*40) @(negedge vif.clk);
      end
    end else begin
      // Host resume K, held for at least 20 ms, followed by HS idle.
      {vif.analog_dp,vif.analog_dm}=2'b01;
      repeat(480*20010) @(negedge vif.clk);
    end
    {vif.analog_dp,vif.analog_dm}=2'b00;
    vif.hs_squelch=1;
    guard=0;
    while((vif.phy_speed !== HS || vif.hs_term_en !== 1'b1) && guard<480*20) begin
      @(negedge vif.clk); guard++;
    end
    if(vif.phy_speed !== HS || vif.hs_term_en !== 1'b1)
      `uvm_error("HS_REVERT_RECOVERY","HS did not return after handshake or host resume")
    repeat(100) @(negedge vif.clk);
    vif.diag_mode=0; env.sie.mon.fault_mode=0;
    p=packet(8'h96,3); p.speed=HS; send_rx(p);
  endtask


  task run_phase(uvm_phase phase);
    usb_packet p;
    phase.raise_objection(this);
    initialize();
    if(vif.speed !== HS)
      `uvm_fatal("CHIRP_GAP_SCOPE","Use USB_SPEED=2 for HS-capable device chirp checks")
    if(vif.phy_speed !== HS || vif.hs_term_en !== 1'b1 || vif.pu_en !== 1'b0)
      `uvm_error("CHIRP_GAP_HS","Legal reset/chirp initialization did not enter HS")
    p=packet(8'h35,3); send_rx(p);
    for(int kind=0;kind<5;kind++) invalid_hub_case(kind);
    check_hs_revert(1);
    check_hs_revert(0);
    `uvm_info("CHIRP_GAP_SUMMARY","Checked HS entry and five invalid or late hub chirp cases with FS recovery",UVM_LOW)
    phase.drop_objection(this);
  endtask
endclass
// REQ-032: digital suspend, short-K rejection and host resume.
class usb_phy_suspend_resume_gap_test extends usb_fault_base;
  `uvm_component_utils(usb_phy_suspend_resume_gap_test)

  function new(string n, uvm_component p);
    super.new(n,p);
  endfunction

  task run_phase(uvm_phase phase);
    logic [1:0] j_state, k_state;
    int idle_clocks, guard, restore_clocks;
    bit was_hs;
    usb_packet p;

    phase.raise_objection(this);
    initialize();
    was_hs=(vif.speed==HS);
    if(vif.phy_speed !== vif.speed)
      `uvm_fatal("SUSP_GAP_SETUP",$sformatf("capability=%0d active speed=%0d",vif.speed,vif.phy_speed))
    // A previously-HS link uses FS polarity during suspend/resume.
    if (was_hs) begin
      j_state=usb_model::symbol(FS,1);
      k_state=usb_model::symbol(FS,0);
    end else begin
      j_state=usb_model::symbol(vif.speed,1);
      k_state=usb_model::symbol(vif.speed,0);
    end
    vif.diag_mode=1;
    env.sie.mon.fault_mode=1;

    if(was_hs) begin
      // Explicit HS activity creates a fresh reference for the idle timer.
      @(negedge vif.clk);
      {vif.analog_dp,vif.analog_dm}=2'b00;
      vif.hs_squelch=0;
      repeat(32) @(negedge vif.clk);
      vif.hs_squelch=1;
      idle_clocks=0;
      while(vif.hs_term_en === 1'b1 && idle_clocks<480*3200) begin
        @(negedge vif.clk); idle_clocks++;
      end
      if(vif.hs_term_en !== 1'b0)
        `uvm_fatal("SUSP_GAP_REVERT","HS termination did not release after idle")
      if(idle_clocks<480*3000 || idle_clocks>480*3125)
        `uvm_error("SUSP_GAP_HS_IDLE",$sformatf("HS termination released after %0d clocks",idle_clocks))
      {vif.analog_dp,vif.analog_dm}=j_state;
      guard=0;
      while(vif.suspended !== 1'b1 && guard<480*900) begin
        @(negedge vif.clk); guard++;
      end
      if(vif.suspended !== 1'b1)
        `uvm_fatal("SUSP_GAP_ENTRY","HS-origin J did not enter suspend")
      if(guard<480*100 || guard>480*875)
        `uvm_error("SUSP_GAP_SAMPLE",$sformatf("HS revert to suspend=%0d clocks",guard))
    end else begin
      // K activity clears the idle count; J begins the measured idle period.
      @(negedge vif.clk);
      {vif.analog_dp,vif.analog_dm}=k_state;
      repeat(480*4) @(negedge vif.clk);
      {vif.analog_dp,vif.analog_dm}=j_state;
      idle_clocks=0;
      while(vif.suspended !== 1'b1 && idle_clocks<480*3200) begin
        @(negedge vif.clk); idle_clocks++;
      end
      if(vif.suspended !== 1'b1)
        `uvm_fatal("SUSP_GAP_ENTRY","LS/FS idle did not enter suspend")
      if(idle_clocks<480*3000)
        `uvm_error("SUSP_GAP_EARLY",$sformatf("Suspend after %0d clocks from J",idle_clocks))
    end
    if(vif.hs_term_en !== 1'b0 || vif.pu_en !== 1'b1 || vif.chirp_k_en !== 1'b0)
      `uvm_error("SUSP_GAP_OUTPUT",$sformatf("hs_term=%b pullup=%b chirp=%b",vif.hs_term_en,vif.pu_en,vif.chirp_k_en))
    `uvm_info("SUSP_GAP_ENTRY",$sformatf("speed=%0d idle_clocks=%0d suspended=%b",vif.speed,idle_clocks,vif.suspended),UVM_LOW)

    // One microsecond of K is shorter than the documented line filter.
    @(negedge vif.clk); {vif.analog_dp,vif.analog_dm}=k_state;
    repeat(480) @(negedge vif.clk);
    {vif.analog_dp,vif.analog_dm}=j_state;
    repeat(480*5) @(negedge vif.clk);
    if(vif.suspended !== 1'b1 || vif.resume_k_en !== 1'b0)
      `uvm_error("SUSP_GAP_GLITCH","Short host K disturbed suspend or caused device K")
    `uvm_info("SUSP_GAP_GLITCH","Checked short K and return to J",UVM_LOW)

    // Hold host K for 20.01 ms. The peer, not the DUT, drives this K.
    @(negedge vif.clk); {vif.analog_dp,vif.analog_dm}=k_state;
    repeat(480*20010) @(negedge vif.clk);
    if(vif.suspended !== 1'b0)
      `uvm_error("SUSP_GAP_HOST_K","Qualified host K did not leave suspend")
    if(vif.resume_k_en !== 1'b0)
      `uvm_error("SUSP_GAP_DEVICE_K","DUT drove remote-wakeup K during host resume")

    // End with SE0. Previously-HS links return to HS idle; LS/FS links
    // finish the low-speed-rate EOP with J.
    @(negedge vif.clk); {vif.analog_dp,vif.analog_dm}=2'b00;
    restore_clocks=0;
    if(was_hs) begin
      while(vif.hs_term_en !== 1'b1 && restore_clocks<640) begin
        @(negedge vif.clk); restore_clocks++;
      end
      if(vif.hs_term_en !== 1'b1)
        `uvm_error("SUSP_GAP_HS_RETURN","HS termination was not restored within two LS bit times")
      vif.hs_squelch=1;
    end else begin
      // Two LS bit times at 480 MHz: 640 clocks.
      repeat(640) @(negedge vif.clk);
      {vif.analog_dp,vif.analog_dm}=j_state;
    end
    guard=0;
    while((vif.phy_speed !== vif.speed || vif.suspended !== 1'b0) && guard<480*20) begin
      @(negedge vif.clk); guard++;
    end
    if(vif.phy_speed !== vif.speed || vif.suspended !== 1'b0)
      `uvm_error("SUSP_GAP_RETURN",$sformatf("cap=%0d active=%0d suspended=%b",vif.speed,vif.phy_speed,vif.suspended))
    `uvm_info("SUSP_GAP_RESULT",$sformatf("speed=%0d hs_restore_clocks=%0d active_speed=%0d suspended=%b",vif.speed,restore_clocks,vif.phy_speed,vif.suspended),UVM_LOW)

    repeat(480*5) @(negedge vif.clk);
    vif.diag_mode=0;
    env.sie.mon.fault_mode=0;
    p=packet(8'h5a,3); p.speed=vif.phy_speed; send_rx(p);
    p=packet(8'h69,3); p.speed=vif.phy_speed; send_tx(p);
    phase.drop_objection(this);
  endtask
endclass
// REQ-033: digital connect controls and HS squelch observation.
class usb_phy_port_detect_gap_test extends usb_fault_base;
  `uvm_component_utils(usb_phy_port_detect_gap_test)

  function new(string n, uvm_component p);
    super.new(n,p);
  endfunction

  task run_phase(uvm_phase phase);
    usb_packet p;
    int guard, idle_clocks;
    bit hs_capable;

    phase.raise_objection(this);
    initialize();
    hs_capable=(vif.speed==HS);
    if(vif.phy_speed !== vif.speed)
      `uvm_fatal("PORT_SETUP",$sformatf("capability=%0d active=%0d",vif.speed,vif.phy_speed))
    if(hs_capable) begin
      if(vif.hs_term_en !== 1'b1 || vif.pu_en !== 1'b0)
        `uvm_error("PORT_INITIAL_HS","Expected HS termination enabled and pull-up control disabled")
    end else if(vif.hs_term_en !== 1'b0 || vif.pu_en !== 1'b1) begin
      `uvm_error("PORT_INITIAL_FSLS","Expected FS/LS pull-up control enabled and HS termination disabled")
    end
    `uvm_info("PORT_INITIAL",$sformatf("capability=%0d active=%0d pu=%b hs_term=%b",vif.speed,vif.phy_speed,vif.pu_en,vif.hs_term_en),UVM_LOW)

    p=packet(8'h35,3); p.speed=vif.phy_speed; send_rx(p);
    p=packet(8'h69,3); p.speed=vif.phy_speed; send_tx(p);

    // Disconnect while idle; do not infer analog impedance from dp/dm.
    vif.diag_mode=1; env.sie.mon.fault_mode=1;
    @(negedge vif.clk);
    vif.connect_en=0; vif.hs_squelch=1;
    {vif.analog_dp,vif.analog_dm}=(vif.speed==LS)?2'b01:2'b10;
    repeat(100) @(negedge vif.clk);
    if(vif.pu_en !== 1'b0 || vif.hs_term_en !== 1'b0 ||
       vif.chirp_k_en !== 1'b0 || vif.resume_k_en !== 1'b0 || vif.suspended !== 1'b0)
      `uvm_error("PORT_DISCONNECT",$sformatf("pu=%b hs_term=%b chirp=%b resume=%b suspended=%b",vif.pu_en,vif.hs_term_en,vif.chirp_k_en,vif.resume_k_en,vif.suspended))
    `uvm_info("PORT_DISCONNECT","Checked disabled control outputs after disconnect",UVM_LOW)

    // Reconnect with capability unchanged. HS-capable devices attach at FS.
    @(negedge vif.clk); vif.connect_en=1;
    repeat(100) @(negedge vif.clk);
    if(vif.pu_en !== 1'b1 || vif.hs_term_en !== 1'b0 || vif.suspended !== 1'b0)
      `uvm_error("PORT_RECONNECT",$sformatf("pu=%b hs_term=%b suspended=%b",vif.pu_en,vif.hs_term_en,vif.suspended))
    if(vif.phy_speed !== (hs_capable ? FS : vif.speed))
      `uvm_error("PORT_RECONNECT_SPEED",$sformatf("capability=%0d active=%0d",vif.speed,vif.phy_speed))
    `uvm_info("PORT_RECONNECT",$sformatf("capability=%0d active=%0d",vif.speed,vif.phy_speed),UVM_LOW)

    if(hs_capable) begin
      // Host reset followed by the hub K-J-K-J-K-J sequence.
      @(negedge vif.clk); {vif.analog_dp,vif.analog_dm}=2'b00;
      guard=0;
      while(vif.chirp_k_en !== 1'b1 && guard<480*20) begin
        @(negedge vif.clk); guard++;
      end
      if(vif.chirp_k_en !== 1'b1)
        `uvm_fatal("PORT_CHIRP_START","Device chirp did not start after reconnect and reset")
      guard=0;
      while(vif.chirp_k_en === 1'b1 && guard<480*7100) begin
        @(negedge vif.clk); guard++;
      end
      if(vif.chirp_k_en !== 1'b0)
        `uvm_fatal("PORT_CHIRP_END","Device chirp did not finish")
      {vif.analog_dp,vif.analog_dm}=2'b00;
      repeat(480*5) @(negedge vif.clk);
      vif.hs_squelch=0;
      for(int i=0;i<6;i++) begin
        {vif.analog_dp,vif.analog_dm}=(i%2==0)?2'b01:2'b10;
        repeat(480*40) @(negedge vif.clk);
      end
      {vif.analog_dp,vif.analog_dm}=2'b00;
      repeat(100) @(negedge vif.clk);
      if(vif.phy_speed !== HS || vif.hs_term_en !== 1'b1 || vif.pu_en !== 1'b0)
        `uvm_fatal("PORT_HS_REENTRY","Reconnect reset/chirp did not restore HS")

      // In this digital model squelch low represents signal present.
      // Keep it low beyond the idle timer and ensure HS remains active.
      repeat(480*3200) @(negedge vif.clk);
      if(vif.hs_term_en !== 1'b1 || vif.suspended !== 1'b0 || vif.phy_speed !== HS)
        `uvm_error("PORT_SQUELCH_ACTIVITY","HS signal-present indication failed to prevent idle reversion")
      `uvm_info("PORT_SQUELCH_ACTIVITY","HS remained active with squelch low for 3.2 ms",UVM_LOW)

      // High indicates no HS signal; observe termination release from
      // the start of that no-signal interval.
      @(negedge vif.clk); vif.hs_squelch=1;
      idle_clocks=0;
      while(vif.hs_term_en === 1'b1 && idle_clocks<480*3200) begin
        @(negedge vif.clk); idle_clocks++;
      end
      if(vif.hs_term_en !== 1'b0)
        `uvm_fatal("PORT_SQUELCH_IDLE","HS termination did not release after no signal")
      if(idle_clocks<480*3000 || idle_clocks>480*3125)
        `uvm_error("PORT_SQUELCH_TIMING",$sformatf("no-signal to termination release=%0d clocks",idle_clocks))
      `uvm_info("PORT_SQUELCH_IDLE",$sformatf("termination released after %0d PHY clocks",idle_clocks),UVM_LOW)
      // Reinitialize via reset and legal chirp; do not switch capability live.
      configure_speed(2);
      vif.diag_mode=1; env.sie.mon.fault_mode=1;
    end

    repeat(100) @(negedge vif.clk);
    vif.diag_mode=0; env.sie.mon.fault_mode=0;
    p=packet(8'h5a,3); p.speed=vif.phy_speed; send_rx(p);
    p=packet(8'h96,3); p.speed=vif.phy_speed; send_tx(p);
    `uvm_info("PORT_SUMMARY",$sformatf("capability=%0d active=%0d; attach, disconnect, reconnect and packet recovery checked",vif.speed,vif.phy_speed),UVM_LOW)
    phase.drop_objection(this);
  endtask
endclass
class usb_phy_testmode_hub_gap_test extends uvm_test;
  `uvm_component_utils(usb_phy_testmode_hub_gap_test)
  function new(string n,uvm_component p); super.new(n,p); endfunction
  task run_phase(uvm_phase phase);
    `uvm_fatal("HUB_SCOPE","Hub/repeater scenarios require hub integration; for device PHY test modes run usb_phy_hs_test_modes_test and usb_phy_testmode_control_corner_test")
  endtask
endclass

class usb_phy_tx_inter_packet_gap_test extends usb_base_test;
  `uvm_component_utils(usb_phy_tx_inter_packet_gap_test)
  function new(string n,uvm_component p); super.new(n,p); endfunction

  task tx_to_tx(int offset,int delay_bits);
    usb_packet_seq first_seq,next_seq; usb_packet first,next;
    int before_n,cpb; longint gap_clks,spec_gap; string role;
    cpb=usb_model::clocks_per_bit(vif.speed);
    while((vif.cycle_count%8)!=((offset+7)%8)) @(negedge vif.clk);
    before_n=env.scb.tx_observed.size();
    first=packet(8'hfc); next=packet(8'h55);
    first_seq=usb_packet_seq::type_id::create("phy31_first"); first_seq.pkt=first;
    next_seq=usb_packet_seq::type_id::create("phy31_next"); next_seq.pkt=next;
    env.scb.expected_tx+=2;
    first_seq.start(env.sie.sqr);
    repeat(delay_bits*cpb) @(negedge vif.clk);
    next_seq.start(env.sie.sqr);
    repeat(120*cpb+100) @(negedge vif.clk);
    if((first.present_cycle%8)!=offset)
      `uvm_error("PHY31_PHASE",$sformatf("Requested phase=%0d actual=%0d",offset,first.present_cycle%8))
    if(env.scb.tx_observed.size()!=before_n+2)
      `uvm_error("PHY31_MISSING","Expected two TX wire frames")
    else begin
      gap_clks=longint'(env.scb.tx_observed[before_n+1].start_cycle)-longint'(env.scb.tx_observed[before_n].end_cycle)-1;
      `uvm_info("PHY31_TX_GAP",$sformatf("speed=%0d phase=%0d requested_delay_bits=%0d released_gap_clocks=%0d",vif.speed,offset,delay_bits,gap_clks),UVM_LOW)
      if(gap_clks<0) `uvm_error("PHY31_OVERLAP","TX frames overlap")
      if(gap_clks<2*cpb) `uvm_error("PHY31_PROJECT_GAP",$sformatf("Released gap=%0d expected at least %0d clocks",gap_clks,2*cpb))
      // Optional USB role-specific check: LS/FS measure from the EOP J;
      // HS host measures from idle. Role must be explicitly selected.
      spec_gap=gap_clks+((vif.speed==HS)?0:cpb);
      if($test$plusargs("CHECK_USB_IPG")) begin
        if(!$value$plusargs("USB_IPG_ROLE=%s",role))
          `uvm_fatal("PHY31_ROLE","+USB_IPG_ROLE=HOST or DEVICE is required with +CHECK_USB_IPG")
        if(role!="HOST" && role!="DEVICE") `uvm_fatal("PHY31_ROLE","Invalid USB_IPG_ROLE")
        if(vif.speed!=HS) begin
          if(spec_gap<2*cpb) `uvm_error("PHY31_USB_GAP","LS/FS gap below selected USB check")
        end else if(role=="HOST") begin
          if(spec_gap<88) `uvm_error("PHY31_USB_GAP","HS host gap below 88 bit times")
        end else `uvm_fatal("PHY31_ROLE","HS device same-direction limit is not specified by this check")
      end
    end
  endtask

  task wait_tx_release();
    int guard;
    guard=0;
    while(vif.tx_valid!==1'b1) begin
      @(negedge vif.clk); guard++;
      if(guard>500000) `uvm_fatal("PHY31_START","TX did not start")
    end
    while(vif.tx_valid===1'b1) begin
      @(negedge vif.clk); guard++;
      if(guard>1000000) `uvm_fatal("PHY31_END","TX did not release")
    end
    if(vif.tx_valid!==1'b0) `uvm_error("PHY31_END","TX enable unknown on release")
  endtask

  task tx_to_peer(int delay_bits);
    usb_packet_seq tx_seq,rx_seq; bit done; int cpb;
    cpb=usb_model::clocks_per_bit(vif.speed); done=0;
    tx_seq=usb_packet_seq::type_id::create("phy31_tx_peer_tx"); tx_seq.pkt=packet(8'h3c,2);
    rx_seq=usb_packet_seq::type_id::create("phy31_tx_peer_rx"); rx_seq.pkt=packet(8'h5a,2);
    env.scb.expected_tx++; tx_seq.start(env.sie.sqr);
    wait_tx_release(); repeat(delay_bits*cpb) @(negedge vif.clk);
    env.scb.expected_rx++;
    fork
      begin rx_seq.start(env.usb.sqr); done=1; end
      begin
        while(!done) begin
          @(negedge vif.clk);
          if(vif.tx_valid!==1'b0) `uvm_error("PHY31_TX_PEER","DUT drove TX during peer RX stimulus")
        end
      end
    join
    repeat(2000) @(negedge vif.clk);
    `uvm_info("PHY31_TX_PEER",$sformatf("TX-to-peer selected delay=%0d bits",delay_bits),UVM_LOW)
  endtask

  task peer_to_tx(int delay_bits);
    usb_packet_seq rx_seq; int cpb,guard;
    cpb=usb_model::clocks_per_bit(vif.speed);
    rx_seq=usb_packet_seq::type_id::create("phy31_peer_tx_rx"); rx_seq.pkt=packet(8'h96,2);
    if(vif.tx_valid!==1'b0) `uvm_error("PHY31_PEER_TX","DUT TX was active before peer packet")
    env.scb.expected_rx++; rx_seq.start(env.usb.sqr);
    guard=0;
    while(vif.rx_active!==1'b0) begin
      @(negedge vif.clk); guard++;
      if(guard>500000) `uvm_fatal("PHY31_RX_END","RX did not return to idle")
    end
    repeat(delay_bits*cpb) @(negedge vif.clk);
    send_tx(packet(8'h69,2));
    `uvm_info("PHY31_PEER_TX",$sformatf("Peer-to-TX selected delay=%0d bits after peer driver release",delay_bits),UVM_LOW)
  endtask

  task run_phase(uvm_phase phase);
    phase.raise_objection(this); initialize();
    for(int offset=0;offset<8;offset++)
      for(int delay_bits=0;delay_bits<4;delay_bits++) tx_to_tx(offset,delay_bits);
    for(int delay_bits=0;delay_bits<4;delay_bits++) begin
      tx_to_peer(delay_bits); peer_to_tx(delay_bits);
    end
    phase.drop_objection(this);
  endtask
endclass

class usb_phy_tx_latency_phase_test extends usb_base_test;
  `uvm_component_utils(usb_phy_tx_latency_phase_test)
  longint min_present,max_present,min_accept,max_accept,min_last_eop,max_last_eop;
  int measured;
  function new(string n,uvm_component p); super.new(n,p); endfunction

  // Locate EOP in captured output symbols, rather than using a predicted
  // packet length as the observation. Valid data is stuffed before EOP.
  function int observed_eop_index(usb_wire_frame frame, int cpb);
    int sync_len,run; logic [1:0] line,previous;
    sync_len=(frame.speed==HS)?32:8; run=0; previous=2'b00;
    for(int i=sync_len;i*cpb<frame.samples.size();i++) begin
      line=frame.samples[i*cpb];
      if(frame.speed!=HS) begin
        if(line===2'b00) return i*cpb;
      end else begin
        if(line===previous && (line===2'b01 || line===2'b10)) run++;
        else run=1;
        previous=line;
        if(run==8) return (i-7)*cpb;
      end
    end
    return -1;
  endfunction

  task one_phase(int offset, int length, byte unsigned value);
    usb_packet p,accepted; usb_wire_frame frame;
    int before_n,cpb,eop_len,eop_index; bit done,saw_underrun,saw_start,saw_release;
    longint release_cycle,present_to_sync,accept_to_sync,last_to_eop,eop_end,release_delay;
    cpb=usb_model::clocks_per_bit(vif.speed); eop_len=(vif.speed==HS)?8:3;
    while((vif.cycle_count%8)!=((offset+7)%8)) @(negedge vif.clk);
    before_n=env.scb.tx_requested.size(); p=packet(value,length); p.gap_clks=0;
    done=0; saw_underrun=0; saw_start=0; saw_release=0; release_cycle=0;
    fork
      begin send_tx(p); done=1; end
      begin
        while(!done) begin
          @(negedge vif.clk);
          if(vif.tx_underrun===1'b1) saw_underrun=1;
          if(vif.tx_valid===1'b1) saw_start=1;
          else if(saw_start && !saw_release && vif.tx_valid===1'b0) begin
            saw_release=1; release_cycle=longint'(vif.cycle_count);
          end
        end
      end
    join
    if(saw_underrun) `uvm_error("PHY34_UNDERRUN",$sformatf("Unexpected underrun at phase=%0d",offset))
    if(!saw_start || !saw_release) `uvm_error("PHY34_RELEASE","TX start or release was not observed")
    if(env.scb.tx_requested.size()!=before_n+1 || env.scb.tx_expected.size()!=before_n+1 || env.scb.tx_observed.size()!=before_n+1) begin
      `uvm_error("PHY34_PACKET","Requested, accepted or observed packet missing")
      return;
    end
    accepted=env.scb.tx_expected[before_n]; frame=env.scb.tx_observed[before_n];
    if((p.present_cycle%8)!=offset)
      `uvm_error("PHY34_PHASE",$sformatf("Requested phase=%0d actual=%0d",offset,p.present_cycle%8))
    present_to_sync=longint'(frame.start_cycle)-longint'(p.present_cycle);
    // A PISO pop may precede the SIE-enabled observation of ready, so this
    // signed value can be negative; report it without inventing a bound.
    accept_to_sync=longint'(frame.start_cycle)-longint'(accepted.accept_cycle);
    if(present_to_sync<cpb+1 || present_to_sync>2*cpb)
      `uvm_error("PHY34_PRESENT",$sformatf("Presentation-to-SYNC latency=%0d outside rev3 range %0d..%0d",present_to_sync,cpb+1,2*cpb))
    eop_index=observed_eop_index(frame,cpb);
    if(eop_index<0) begin
      `uvm_error("PHY34_EOP","EOP was not located in captured symbols")
      return;
    end
    last_to_eop=longint'(frame.start_cycle)+longint'(eop_index)-longint'(accepted.last_accept_cycle);
    eop_end=longint'(frame.start_cycle)+longint'(eop_index+eop_len*cpb)-1;
    release_delay=release_cycle-eop_end;
    `uvm_info("PHY34_LATENCY",$sformatf("speed=%0d phase=%0d bytes=%0d present_to_sync=%0d accept_to_sync=%0d last_accept_to_eop=%0d eop_end_to_release=%0d clocks",vif.speed,offset,length,present_to_sync,accept_to_sync,last_to_eop,release_delay),UVM_LOW)
    if(eop_end!=longint'(frame.end_cycle))
      `uvm_error("PHY34_EOP_END",$sformatf("EOP end=%0d last active clock=%0d",eop_end,frame.end_cycle))
    if(saw_release && release_delay!=1)
      `uvm_error("PHY34_RELEASE",$sformatf("Expected release on clock following final EOP sample, got %0d",release_delay))
    if(measured==0) begin
      min_present=present_to_sync; max_present=present_to_sync;
      min_accept=accept_to_sync; max_accept=accept_to_sync;
      min_last_eop=last_to_eop; max_last_eop=last_to_eop;
    end else begin
      if(present_to_sync<min_present) min_present=present_to_sync;
      if(present_to_sync>max_present) max_present=present_to_sync;
      if(accept_to_sync<min_accept) min_accept=accept_to_sync;
      if(accept_to_sync>max_accept) max_accept=accept_to_sync;
      if(last_to_eop<min_last_eop) min_last_eop=last_to_eop;
      if(last_to_eop>max_last_eop) max_last_eop=last_to_eop;
    end
    measured++;
  endtask

  task run_phase(uvm_phase phase);
    int long_length;
    phase.raise_objection(this); initialize(); measured=0;
    long_length=(vif.speed==LS)?3:16;
    for(int offset=0;offset<8;offset++) begin
      one_phase(offset,3,8'h5a);
      one_phase(offset,long_length,8'hff);
    end
    if(measured!=16) `uvm_error("PHY34_COUNT",$sformatf("Expected 16 measured packets, got %0d",measured))
    if(measured>0)
      `uvm_info("PHY34_SUMMARY",$sformatf("speed=%0d packets=%0d presentation_to_sync=%0d..%0d accept_to_sync=%0d..%0d last_accept_to_eop=%0d..%0d clocks",vif.speed,measured,min_present,max_present,min_accept,max_accept,min_last_eop,max_last_eop),UVM_LOW)
    phase.drop_objection(this);
  endtask
endclass

// Separate RX interruption tests. The peer continues driving the packet tail;
// after idle and reset recovery no stale buffered output may remain.
class usb_phy_reset_rx_inflight_test extends usb_fault_base;
  `uvm_component_utils(usb_phy_reset_rx_inflight_test)
  function new(string n,uvm_component p); super.new(n,p); endfunction
  task interrupted_rx(bit stall_sie, int symbol_offset, int reset_phase=-1);
    logic [1:0] b[$]; usb_packet p; int cpb,sync_len;
    cpb=usb_model::clocks_per_bit(vif.speed); sync_len=(vif.speed==HS)?32:8;
    p=packet(8'h55,32); usb_model::encode(p,b);
    vif.diag_mode=1; if(stall_sie) vif.sie_gate=0;
    fork
      drive_symbols(b,2083.333333*cpb);
      begin
        repeat(symbol_offset*cpb) @(negedge vif.clk);
        if(reset_phase>=0) while((vif.cycle_count%8)!=reset_phase) @(negedge vif.clk);
        vif.rst_n=0; repeat(20) @(negedge vif.clk); vif.rst_n=1;
      end
    join
    if(stall_sie) vif.sie_gate=1;
    repeat(4000) @(negedge vif.clk);
    if(vif.rx_active!==0 || vif.rx_valid!==0)
      `uvm_error("RESET_RX_STALE","RX output remains active after reset and idle")
    configure_speed(int'(vif.speed));
    clean_recovery();
  endtask
  task run_phase(uvm_phase phase);
    phase.raise_objection(this); initialize();
    begin
      int sync_len=(vif.speed==HS)?32:8;
      interrupted_rx(0,2);                  // RX SYNC acquisition
      interrupted_rx(0,sync_len+40);      // RX data
      interrupted_rx(0,sync_len+256);     // RX EOP start, 32 x 0x55, no stuffing
      interrupted_rx(1,sync_len+40);      // buffered data while SIE stalled
    end
    phase.drop_objection(this);
  endtask
endclass


//////   cdr_test///////////////////

class usb_phy_cdr_lock_recovery_test extends usb_fault_base;
  `uvm_component_utils(usb_phy_cdr_lock_recovery_test)
  function new(string n,uvm_component p); super.new(n,p); endfunction

  task check_cadence(int phase_index);
    usb_packet p; int cpb,samples,gap,previous; bit bad_gap;
    cpb=usb_model::clocks_per_bit(vif.speed);
    p=packet(8'h00,16); samples=0; previous=-1; bad_gap=0;
    fork
      timed_packet(p,0.0,0.0,phase_index*200.0);
      begin
        // Skip acquisition before measuring the middle of the packet.
        repeat(20*cpb) @(posedge vif.clk);
        for(int t=0;t<80*cpb;t++) begin
          @(posedge vif.clk);
          if(vif.cdr_strobe===1'b1) begin
            samples++;
            if(previous>=0) begin
              gap=t-previous;
              if(gap<cpb-2 || gap>cpb+2) bad_gap=1;
            end
            previous=t;
          end
        end
      end
    join
    `uvm_info("PHY05_CADENCE",$sformatf("speed=%0d phase=%0d samples=%0d bad_gap=%0b",vif.speed,phase_index,samples,bad_gap),UVM_LOW)
    if(samples<78 || samples>82 || bad_gap)
      `uvm_error("PHY05_CADENCE",$sformatf("phase=%0d samples=%0d bad_gap=%0b",phase_index,samples,bad_gap))
  endtask

  task idle_disturbance(logic [1:0] value, int clocks);
    logic [1:0] idle; int before_rx;
    idle=usb_model::symbol(vif.speed,1);
    before_rx=env.scb.rx_observed.size();
    @(negedge vif.clk); {vif.analog_dp,vif.analog_dm}=value;
    repeat(clocks) @(negedge vif.clk);
    {vif.analog_dp,vif.analog_dm}=idle;
    repeat(4000) @(negedge vif.clk);
    if(env.scb.rx_observed.size()!=before_rx || vif.rx_active!==1'b0)
      `uvm_error("PHY05_GHOST",$sformatf("Unexpected RX packet/activity after idle disturbance %b",value))
    clean_recovery();
  endtask

  task run_phase(uvm_phase phase);
    int cpb;
    phase.raise_objection(this); initialize();
    if(vif.speed==HS)
      `uvm_fatal("PHY05_SCOPE","PHY-05 covers LS/FS acquisition; run with USB_SPEED=0 or 1")
    cpb=usb_model::clocks_per_bit(vif.speed);
    `uvm_info("PHY05_CASE","LS/FS phase sweep and recovered-strobe cadence",UVM_LOW)
    for(int i=0;i<8;i++) check_cadence(i);
    `uvm_info("PHY05_CASE","Idle disturbances followed by scored clean packets",UVM_LOW)
    // The default top has DEGLITCH_CNT=1; no claim is made that a one-clock
    // pulse is filtered. Check for ghost RX and subsequent packet recovery.
    idle_disturbance(usb_model::symbol(vif.speed,0),1);
    idle_disturbance(2'b00,cpb);
    idle_disturbance(2'b11,cpb);
    `uvm_info("PHY05_CASE","Reset and packet reacquisition",UVM_LOW)
    @(negedge vif.clk); vif.rst_n=0; repeat(20) @(negedge vif.clk);
    vif.rst_n=1; repeat(80) @(negedge vif.clk);
    if(vif.rx_active!==1'b0 || vif.rx_valid!==1'b0)
      `uvm_error("PHY05_RESET","Unexpected RX activity after reset")
    clean_recovery();
    phase.drop_objection(this);
  endtask
endclass

//usb_phy_cdr_timing_stress_test//
class usb_phy_cdr_timing_stress_test extends usb_fault_base;
  `uvm_component_utils(usb_phy_cdr_timing_stress_test)
  function new(string n,uvm_component p); super.new(n,p); endfunction

  task characterize_out_of_range(int sign);
    logic [1:0] bits[$]; usb_packet p; real ppm,period_ps; int cpb;
    cpb=usb_model::clocks_per_bit(vif.speed);
    ppm=sign*((vif.speed==LS)?30000.0:((vif.speed==FS)?5000.0:10000.0));
    period_ps=2083.333333*cpb*(1.0+ppm/1000000.0);
    p=packet(8'h55,16); usb_model::encode(p,bits);
    observe_begin(); drive_symbols(bits,period_ps,0.0,700.0); observe_end();
    `uvm_info("PHY06_OUT_OF_RANGE",$sformatf("speed=%0d offset_ppm=%0f rx_bytes=%0d error=%0b; characterization only",vif.speed,ppm,env.sie.mon.fault_bytes.size(),env.sie.mon.saw_error),UVM_LOW)
    // Recovery is a required, normally scored nominal packet.
    clean_recovery();
  endtask

  task run_phase(uvm_phase phase);
    real ppm,jitter_ps,phase_ps; int case_count;
    phase.raise_objection(this); initialize(); case_count=0;
    if(vif.speed==HS) begin
      // The supplied HS path is a phase-aligned retimer, not an asynchronous
      // recovery loop. Score nominal HS packets; do not claim a jitter mask.
      `uvm_warning("PHY06_HS_SCOPE","HS compliant asynchronous phase/frequency tolerance is not established by the supplied retimer interface")
      for(int i=0;i<8;i++) begin
        `uvm_info("PHY06_CASE",$sformatf("HS nominal aligned packet %0d",i),UVM_LOW)
        timed_packet(packet(byte'(i),16,1),0.0,0.0,0.0);
        case_count++;
      end
    end else begin
      // ?250 ppm is within the tighter 500 ppm source accuracy. Alternating
      // +/-20 ps symbol perturbation is stress stimulus, not a USB jitter mask.
      for(int phase_index=0;phase_index<8;phase_index++) begin
        for(int ppm_index=0;ppm_index<3;ppm_index++) begin
          for(int jitter_index=0;jitter_index<2;jitter_index++) begin
            case(ppm_index) 0:ppm=-250.0; 1:ppm=0.0; default:ppm=250.0; endcase
            jitter_ps=(jitter_index==0)?0.0:20.0;
            phase_ps=phase_index*200.0;
            `uvm_info("PHY06_CASE",$sformatf("speed=%0d phase_ps=%0f ppm=%0f jitter_ps=%0f",vif.speed,phase_ps,ppm,jitter_ps),UVM_LOW)
            timed_packet(packet(byte'(phase_index+ppm_index),16,1),ppm,jitter_ps,phase_ps);
            case_count++;
          end
        end
      end
    end
    if(case_count==0) `uvm_error("PHY06_EMPTY","No nominal CDR timing cases executed")
    // Out-of-range response is informational; the next nominal packet must pass.
    characterize_out_of_range(-1);
    characterize_out_of_range(1);
    `uvm_info("PHY06_SUMMARY",$sformatf("speed=%0d scored nominal cases=%0d; out-of-range cases=2",vif.speed,case_count),UVM_LOW)
    phase.drop_objection(this);
  endtask
endclass

//usb_phy_cdr_random_timing_test 

class usb_phy_cdr_random_timing_test extends usb_fault_base;
  `uvm_component_utils(usb_phy_cdr_random_timing_test)
 
  function new(string n,uvm_component p);
    super.new(n,p);
  endfunction
 
  task idle_glitch();
    logic [1:0] idle,k;
    int cpb;
 
    cpb=usb_model::clocks_per_bit(vif.speed);
    idle=(vif.speed==HS)?2'b00:usb_model::symbol(vif.speed,1);
    k=usb_model::symbol(vif.speed,0);
 
    @(negedge vif.clk);
    {vif.analog_dp,vif.analog_dm}=k;
 
    @(negedge vif.clk);
    {vif.analog_dp,vif.analog_dm}=idle;
 
    repeat(4*cpb+16) @(negedge vif.clk);
  endtask
 
  task characterize_invalid_rate(int speed,int sign);
    usb_packet p;
    logic [1:0] bits[$];
    real ppm,period_ps;
    int cpb;
 
    @(negedge vif.clk);
    vif.speed=speed_t'(speed);
 
    {vif.analog_dp,vif.analog_dm}=usb_model::symbol(vif.speed,1);
    repeat(40) @(negedge vif.clk);
 
    cpb=usb_model::clocks_per_bit(vif.speed);
 
    ppm=sign*((speed==0)?30000.0:5000.0);
    period_ps=2083.333333*cpb*(1.0+ppm/1000000.0);
 
    p=packet(8'h55,16);
    usb_model::encode(p,bits);
 
    observe_begin();
    drive_symbols(bits,period_ps,0.0,700.0);
    observe_end();
 
    `uvm_info("PHY19_INVALID",
      $sformatf("speed=%0d ppm=%0f bytes=%0d error=%0b; characterization only",
      speed,ppm,env.sie.mon.fault_bytes.size(),env.sie.mon.saw_error),
      UVM_LOW)
 
    clean_recovery();
  endtask
 
  task run_phase(uvm_phase phase);
 
    int n=50;
    int choice,phase_index,ppm_choice,jitter_choice;
    int len,pattern;
    int speed_hits[3];
    int phase_hits[3][8];
    int glitch_count;
 
    real ppm,jitter_ps,phase_ps;
 
    usb_packet p;
 
    phase.raise_objection(this);
    initialize();
 
    if($value$plusargs("PACKETS=%d",n)) begin end
 
    if(n<1)
      `uvm_fatal("PHY19_COUNT","PACKETS must be positive")
 
    foreach(speed_hits[i])
      speed_hits[i]=0;
 
    foreach(phase_hits[i,j])
      phase_hits[i][j]=0;
 
    glitch_count=0;
 
    repeat(n) begin
 
      choice=$urandom_range(2,0);
 
      if(vif.tx_valid!==1'b0 || vif.rx_active!==1'b0)
        `uvm_error("PHY19_SPEED",
          "Speed changed while a path was active")
 
      @(negedge vif.clk);
      vif.speed=speed_t'(choice);
 
      {vif.analog_dp,vif.analog_dm}=
        (choice==2)?2'b00:usb_model::symbol(vif.speed,1);
 
      repeat(40) @(negedge vif.clk);
 
      speed_hits[choice]++;
 
      if(choice==2) begin
        phase_index=0;
        phase_ps=0.0;
        ppm=0.0;
        jitter_ps=0.0;
      end
      else begin
        phase_index=$urandom_range(7,0);
 
        ppm_choice=$urandom_range(2,0);
        jitter_choice=$urandom_range(1,0);
 
        case(ppm_choice)
          0: ppm=-250.0;
          1: ppm=0.0;
          default: ppm=250.0;
        endcase
 
        jitter_ps=(jitter_choice==0)?0.0:20.0;
        phase_ps=phase_index*250.0;
      end
 
      phase_hits[choice][phase_index]++;
 
      if($urandom_range(3,0)==0) begin
        idle_glitch();
        glitch_count++;
      end
 
      len=(choice==0)?$urandom_range(8,1):
                       $urandom_range(64,1);
 
      pattern=$urandom_range(4,0);
 
      p=usb_packet_builder::data0(vif.speed,len,pattern);
 
      `uvm_info("PHY19_CASE",
        $sformatf("speed=%0d bytes=%0d phase_ps=%0f ppm=%0f jitter_ps=%0f",
        choice,p.data.size(),phase_ps,ppm,jitter_ps),
        UVM_MEDIUM)
 
      timed_packet(p,ppm,jitter_ps,phase_ps);
 
    end
 
    for(int speed=0;speed<3;speed++) begin
 
      `uvm_info("PHY19_COUNT",
        $sformatf("speed=%0d packets=%0d",
        speed,speed_hits[speed]),UVM_LOW)
 
      for(int k=0;k<8;k++) begin
        `uvm_info("PHY19_PHASE",
          $sformatf("speed=%0d phase=%0d count=%0d",
          speed,k,phase_hits[speed][k]),UVM_LOW)
      end
 
      if(n>=30 && speed_hits[speed]==0)
        `uvm_error("PHY19_COVER",
          $sformatf("No nominal packets at speed=%0d",speed))
 
    end
 
    `uvm_info("PHY19_GLITCH",
      $sformatf("idle input glitches=%0d",glitch_count),UVM_LOW)
 
    for(int speed=0;speed<2;speed++) begin
      characterize_invalid_rate(speed,-1);
      characterize_invalid_rate(speed,1);
    end
 
    `uvm_warning("PHY19_SCOPE",
      "No external CDR enable or lock indication exists at phy_top; complete jitter-mask and lock/loss coverage remains open")
 
    phase.drop_objection(this);
 
  endtask
 
endclass



// PHY CDR first-strobe alignment test for LS and FS.
class usb_phy_cdr_first_strobe_alignment_test extends usb_fault_base;

  `uvm_component_utils(usb_phy_cdr_first_strobe_alignment_test)

  string cdr_edge_detect_path;
  string cdr_dp_out_path;
  string cdr_dm_out_path;

  function new(string n, uvm_component p);
    super.new(n,p);
  endfunction

  function void load_cdr_paths(bit need_edge_detect);

    cdr_dp_out_path =
      "top_tb.dut.dut_cdr.u_cdr_fs_ls.dp_out";

    cdr_dm_out_path =
      "top_tb.dut.dut_cdr.u_cdr_fs_ls.dm_out";

    cdr_edge_detect_path =
      "top_tb.dut.dut_cdr.u_cdr_fs_ls.u_edge_detect.edge_detect";

  endfunction

  task read_cdr_bit(input string path, output logic value);

    uvm_hdl_data_t hdl_value;

    if(!uvm_hdl_read(path,hdl_value))
      `uvm_fatal("CDR_HDL_READ",
        $sformatf("Cannot read HDL path %s",path))

    value=hdl_value[0];

  endtask

  task read_cdr_pair(output logic [1:0] value);

    logic dp_value;
    logic dm_value;

    read_cdr_bit(cdr_dp_out_path,dp_value);
    read_cdr_bit(cdr_dm_out_path,dm_value);

    value={dp_value,dm_value};

  endtask

  task select_idle_speed(input int speed_value);

    logic [1:0] idle_value;

    if(speed_value!=0 && speed_value!=1)
      `uvm_fatal("CDR_SPEED","This testcase supports LS and FS only")

    if(vif.tx_valid!==1'b0 || vif.rx_active!==1'b0)
      `uvm_fatal("CDR_SPEED","Speed change attempted while TX or RX is active")

    @(negedge vif.clk);

    vif.speed=speed_t'(speed_value);

    idle_value=usb_model::symbol(vif.speed,1);

    {vif.analog_dp,vif.analog_dm}=idle_value;

    repeat(40) @(negedge vif.clk);

  endtask

  task check_alignment(input int speed_value);

    usb_packet p;
    logic [1:0] bits[$];
    logic [1:0] expected_pair;
    logic edge_value;
    logic [1:0] idle_value;

    int cpb;
    int first_edge_index;
    int expected_first_delta;
    int cycle_count;
    int edge_cycle;
    int sample_count;
    int expected_samples;
    int timeout_clks;

    bit edge_seen;

    select_idle_speed(speed_value);

    cpb=usb_model::clocks_per_bit(vif.speed);

    p=packet(8'h55,16);

    usb_model::encode(p,bits);

    idle_value=usb_model::symbol(vif.speed,1);

    first_edge_index=-1;

    for(int i=0;i<bits.size();i++) begin
      if(bits[i][1]!==idle_value[1]) begin
        first_edge_index=i;
        break;
      end
    end

    if(first_edge_index<0)
      `uvm_fatal("CDR_SETUP",
        "Encoded packet has no initial D+ transition")

    expected_samples=bits.size()-first_edge_index;

    expected_first_delta=(speed_value==0)?161:21;

    timeout_clks=(expected_samples+4)*cpb;

    cycle_count=0;
    edge_cycle=-1;
    sample_count=0;
    edge_seen=0;

    env.scb.expected_rx++;
    env.scb.write_peer_rx(p);

    `uvm_info("CDR_ALIGN_START",
      $sformatf("Starting alignment test speed=%0d expected_first_strobe=%0d",
      speed_value,expected_first_delta),UVM_LOW)

    fork

      begin : cdr_monitor

        while(sample_count<expected_samples &&
              cycle_count<timeout_clks) begin

          @(posedge vif.clk);
          #1ps;

          cycle_count++;

          read_cdr_bit(cdr_edge_detect_path,edge_value);

          if(!edge_seen && edge_value===1'b1) begin

            edge_seen=1;
            edge_cycle=cycle_count;

            `uvm_info("CDR_EDGE",
              $sformatf("First edge detected at cycle=%0d speed=%0d",
              edge_cycle,speed_value),UVM_LOW)

          end

          if(edge_seen &&
             cycle_count>edge_cycle &&
             vif.cdr_strobe===1'b1) begin

            if(sample_count==0) begin

              if((cycle_count-edge_cycle)<(expected_first_delta-1) ||
                 (cycle_count-edge_cycle)>(expected_first_delta+1)) begin

                `uvm_error("CDR_FIRST_STROBE",
                  $sformatf(
                  "speed=%0d expected_delta=%0d actual_delta=%0d clocks",
                  speed_value,
                  expected_first_delta,
                  cycle_count-edge_cycle))

              end
              else begin

                `uvm_info("CDR_FIRST_STROBE",
                  $sformatf("First strobe timing PASS: speed=%0d delta=%0d",
                  speed_value,cycle_count-edge_cycle),UVM_LOW)

              end

            end

            read_cdr_pair(expected_pair);

            if(expected_pair!==bits[first_edge_index+sample_count]) begin

              `uvm_error("CDR_SAMPLE_ALIGN",
                $sformatf(
                "speed=%0d sample=%0d expected=%b actual=%b",
                speed_value,
                first_edge_index+sample_count,
                bits[first_edge_index+sample_count],
                expected_pair))

            end

            sample_count++;

          end

        end

      end

      begin : cdr_driver

        drive_symbols(bits,2083.333333*cpb,0.0,0.0);

      end

    join

    if(!edge_seen)
      `uvm_error("CDR_NO_EDGE",
        "No LS/FS edge_detect event was observed")

    if(sample_count!=expected_samples)
      `uvm_error("CDR_STROBE_COUNT",
        $sformatf(
        "speed=%0d expected_samples=%0d observed_samples=%0d",
        speed_value,
        expected_samples,
        sample_count))

    repeat(4000) @(negedge vif.clk);

    `uvm_info("CDR_ALIGN_SUMMARY",
      $sformatf(
      "speed=%0d first_edge_symbol=%0d expected_first_strobe=%0d samples=%0d",
      speed_value,
      first_edge_index,
      expected_first_delta,
      sample_count),
      UVM_LOW)

  endtask

  task run_phase(uvm_phase phase);

    phase.raise_objection(this);

    initialize();

    load_cdr_paths(1'b1);

    `uvm_info("CDR_TEST","LS first strobe alignment test",UVM_LOW)

    check_alignment(0);

    `uvm_info("CDR_TEST","FS first strobe alignment test",UVM_LOW)

    check_alignment(1);

    phase.drop_objection(this);

  endtask

endclass

//usb_phy_cdr_timing_boundary_test

class usb_phy_cdr_timing_boundary_test extends usb_fault_base;

  `uvm_component_utils(usb_phy_cdr_timing_boundary_test)

  function new(string n, uvm_component p);
    super.new(n,p);
  endfunction

  task select_test_speed(input int speed_value);

    if(vif.tx_valid!==1'b0 || vif.rx_active!==1'b0)
      `uvm_fatal("CDR_SPEED",
        "Speed change attempted while TX or RX is active")

    @(negedge vif.clk);
    vif.speed=speed_t'(speed_value);

    {vif.analog_dp,vif.analog_dm}=
      usb_model::symbol(vif.speed,1);

    repeat(40) @(negedge vif.clk);

  endtask

  task run_compliant_case(
    input real frequency_ppm,
    input real phase_ps,
    input byte pattern,
    input string case_name
  );

    usb_packet p;
    logic [1:0] bits[$];

    real nominal_period_ps;
    real period_ps;

    int ppm_bucket;

    p=packet(pattern,16);

    nominal_period_ps=
      2083.333333*usb_model::clocks_per_bit(p.speed);

    period_ps=nominal_period_ps/
              (1.0+frequency_ppm/1000000.0);

    usb_model::encode(p,bits);

    env.scb.expected_rx++;
    env.scb.write_peer_rx(p);

    ppm_bucket=(frequency_ppm<0.0)?-1:
               ((frequency_ppm>0.0)?1:0);

    timing_cg.sample(
      int'(p.speed),
      int'(phase_ps/250.0),
      ppm_bucket
    );

    `uvm_info("CDR_BOUNDARY_CASE",
      $sformatf(
      "speed=%0d case=%s frequency_ppm=%0f phase_ps=%0f pattern=%02h",
      p.speed,case_name,frequency_ppm,phase_ps,pattern),
      UVM_LOW)

    drive_symbols(bits,period_ps,0.0,phase_ps);

    repeat(4000) @(negedge vif.clk);

  endtask

  task characterize_outside_limit(
    input int speed_value,
    input real frequency_ppm
  );

    usb_packet p;
    logic [1:0] bits[$];

    real nominal_period_ps;
    real period_ps;

    int cpb;

    select_test_speed(speed_value);

    cpb=usb_model::clocks_per_bit(vif.speed);

    nominal_period_ps=2083.333333*cpb;

    period_ps=nominal_period_ps/
              (1.0+frequency_ppm/1000000.0);

    p=packet(8'h55,16);

    usb_model::encode(p,bits);

    `uvm_info("CDR_OUT_OF_RANGE",
      $sformatf(
      "Characterization only: speed=%0d frequency_ppm=%0f",
      speed_value,frequency_ppm),
      UVM_LOW)

    observe_begin();

    drive_symbols(bits,period_ps,0.0,1000.0);

    observe_end();

    `uvm_info("CDR_OUT_OF_RANGE_RESULT",
      $sformatf(
      "speed=%0d ppm=%0f received_bytes=%0d error=%0b",
      speed_value,
      frequency_ppm,
      env.sie.mon.fault_bytes.size(),
      env.sie.mon.saw_error),
      UVM_LOW)

    clean_recovery();

  endtask

  task run_speed_boundary(input int speed_value);

    int limit_ppm;
    int inside_ppm;

    real phase_ps;

    if(speed_value==0) begin
      limit_ppm=15000;
    end
    else begin
      limit_ppm=2500;
    end

    inside_ppm=limit_ppm-100;

    select_test_speed(speed_value);

    `uvm_info("CDR_BOUNDARY",
      $sformatf(
      "Starting timing boundary test speed=%0d limit=%0d ppm",
      speed_value,limit_ppm),
      UVM_LOW)

    for(int phase_index=0;phase_index<4;phase_index++) begin

      case(phase_index)
        0: phase_ps=0.0;
        1: phase_ps=500.0;
        2: phase_ps=1000.0;
        3: phase_ps=1500.0;
        default: phase_ps=0.0;
      endcase

      `uvm_info("CDR_PHASE",
        $sformatf(
        "speed=%0d phase_ps=%0f",
        speed_value,phase_ps),
        UVM_LOW)

      run_compliant_case(
        0.0,phase_ps,8'h55,"NOMINAL");

      run_compliant_case(
        -inside_ppm,phase_ps,8'hFF,"NEGATIVE_INSIDE");

      run_compliant_case(
        inside_ppm,phase_ps,8'hFF,"POSITIVE_INSIDE");

      run_compliant_case(
        -limit_ppm,phase_ps,8'h55,"NEGATIVE_BOUNDARY");

      run_compliant_case(
        limit_ppm,phase_ps,8'hFF,"POSITIVE_BOUNDARY");

    end

    `uvm_info("CDR_BOUNDARY",
      $sformatf(
      "Completed compliant timing cases for speed=%0d",
      speed_value),
      UVM_LOW)

    characterize_outside_limit(
      speed_value,-(limit_ppm+100));

    characterize_outside_limit(
      speed_value,(limit_ppm+100));

  endtask

  task run_phase(uvm_phase phase);

    phase.raise_objection(this);

    initialize();

    `uvm_info("CDR_TEST",
      "LS timing boundary verification",
      UVM_LOW)

    run_speed_boundary(0);

    `uvm_info("CDR_TEST",
      "FS timing boundary verification",
      UVM_LOW)

    run_speed_boundary(1);

    `uvm_info("CDR_TEST",
      "CDR timing boundary test completed",
      UVM_LOW)

    phase.drop_objection(this);

  endtask

endclass


//usb_phy_cdr_hs_retimer_mux_test
class usb_phy_cdr_hs_retimer_mux_test extends usb_fault_base;

  `uvm_component_utils(usb_phy_cdr_hs_retimer_mux_test)

  string hs_en_path;
  string hs_dp_meta_path;
  string hs_dp_ff_path;
  string hs_dm_meta_path;
  string hs_dm_ff_path;
  string hs_dp_out_path;
  string hs_dm_out_path;
  string hs_strobe_path;

  string lsfs_dp_out_path;
  string lsfs_dm_out_path;
  string lsfs_strobe_path;

  string mux_dp_out_path;
  string mux_dm_out_path;
  string mux_strobe_path;
  string is_hs_path;

  function new(string n, uvm_component p);
    super.new(n,p);
  endfunction

  function void load_cdr_paths();

    hs_en_path =
      "top_tb.dut.dut_cdr.u_cdr_hs.en";

    hs_dp_meta_path =
      "top_tb.dut.dut_cdr.u_cdr_hs.dp_meta";

    hs_dp_ff_path =
      "top_tb.dut.dut_cdr.u_cdr_hs.dp_ff";

    hs_dm_meta_path =
      "top_tb.dut.dut_cdr.u_cdr_hs.dm_meta";

    hs_dm_ff_path =
      "top_tb.dut.dut_cdr.u_cdr_hs.dm_ff";

    hs_dp_out_path =
      "top_tb.dut.dut_cdr.u_cdr_hs.dp_out";

    hs_dm_out_path =
      "top_tb.dut.dut_cdr.u_cdr_hs.dm_out";

    hs_strobe_path =
      "top_tb.dut.dut_cdr.u_cdr_hs.cdr_strobe";

    lsfs_dp_out_path =
      "top_tb.dut.dut_cdr.u_cdr_fs_ls.dp_out";

    lsfs_dm_out_path =
      "top_tb.dut.dut_cdr.u_cdr_fs_ls.dm_out";

    lsfs_strobe_path =
      "top_tb.dut.dut_cdr.u_cdr_fs_ls.cdr_strobe";

    mux_dp_out_path =
      "top_tb.dut.dut_cdr.dp_out";

    mux_dm_out_path =
      "top_tb.dut.dut_cdr.dm_out";

    mux_strobe_path =
      "top_tb.dut.dut_cdr.cdr_strobe";

    is_hs_path =
      "top_tb.dut.dut_cdr.is_hs";

  endfunction

  task read_cdr_bit(input string path, output logic value);

    uvm_hdl_data_t hdl_value;

    if(!uvm_hdl_read(path,hdl_value))
      `uvm_fatal("CDR_HDL_READ",
        $sformatf("Cannot read HDL path %s",path))

    value=hdl_value[0];

  endtask

  task read_cdr_pair(
    input string dp_path,
    input string dm_path,
    output logic [1:0] value
  );

    logic dp_value;
    logic dm_value;

    read_cdr_bit(dp_path,dp_value);
    read_cdr_bit(dm_path,dm_value);

    value={dp_value,dm_value};

  endtask

  task select_speed_idle(input int speed_value);

    logic [1:0] idle_value;

    if(speed_value<0 || speed_value>2)
      `uvm_fatal("CDR_SPEED","Invalid USB speed")

    if(vif.tx_valid!==1'b0 || vif.rx_active!==1'b0)
      `uvm_fatal("CDR_SPEED",
        "Speed change attempted while TX or RX is active")

    if(vif.tx_valid!==1'b0 || vif.rx_active!==1'b0)
      `uvm_fatal("CDR_SPEED","PHY is not idle")

    if(speed_value==2)
      idle_value=2'b00;
    else
      idle_value=usb_model::symbol(speed_t'(speed_value),1);

    @(negedge vif.clk);
    #1ps;

    vif.speed=speed_t'(speed_value);

    vif.analog_dp=idle_value[1];
    vif.analog_dm=idle_value[0];

    repeat(5) @(negedge vif.clk);
    #1ps;

  endtask

  task check_mux_selection(input int speed_value);

    logic is_hs_value;
    logic hs_en_value;
    logic hs_strobe_value;
    logic lsfs_strobe_value;
    logic mux_strobe_value;

    logic [1:0] hs_pair;
    logic [1:0] lsfs_pair;
    logic [1:0] mux_pair;
    logic [1:0] expected_idle;

    logic expected_hs;
    logic selected_strobe;

    read_cdr_bit(is_hs_path,is_hs_value);
    read_cdr_bit(hs_en_path,hs_en_value);

    read_cdr_bit(hs_strobe_path,hs_strobe_value);
    read_cdr_bit(lsfs_strobe_path,lsfs_strobe_value);
    read_cdr_bit(mux_strobe_path,mux_strobe_value);

    read_cdr_pair(hs_dp_out_path,hs_dm_out_path,hs_pair);

    read_cdr_pair(
      lsfs_dp_out_path,
      lsfs_dm_out_path,
      lsfs_pair
    );

    read_cdr_pair(
      mux_dp_out_path,
      mux_dm_out_path,
      mux_pair
    );

    expected_hs=(speed_value==2);

    if(is_hs_value!==expected_hs)
      `uvm_error("CDR_MUX_SELECT",
        $sformatf("speed=%0d expected is_hs=%0b actual=%0b",
        speed_value,expected_hs,is_hs_value))

    if(hs_en_value!==expected_hs)
      `uvm_error("CDR_HS_ENABLE",
        $sformatf("speed=%0d expected HS en=%0b actual=%0b",
        speed_value,expected_hs,hs_en_value))

    if(speed_value==2) begin

      expected_idle=2'b00;
      selected_strobe=hs_strobe_value;

      if(hs_strobe_value!==1'b1)
        `uvm_error("CDR_HS_STROBE",
          "HS strobe is not high while HS is enabled")

      if(lsfs_strobe_value!==1'b0)
        `uvm_error("CDR_LSFS_DISABLE",
          "LS/FS strobe should be inactive in HS mode")

    end
    else begin

      expected_idle=usb_model::symbol(speed_t'(speed_value),1);
      selected_strobe=lsfs_strobe_value;

      if(hs_strobe_value!==1'b0)
        `uvm_error("CDR_HS_DISABLE",
          "HS strobe should be inactive in LS/FS mode")

      if(hs_pair!==2'b00)
        `uvm_error("CDR_HS_IDLE",
          $sformatf("Inactive HS outputs are not idle: %b",hs_pair))

    end

    if(mux_pair!==expected_idle)
      `uvm_error("CDR_MUX_IDLE",
        $sformatf(
        "speed=%0d expected idle=%b actual mux=%b",
        speed_value,expected_idle,mux_pair))

    if(speed_value==2) begin

      if(mux_pair!==hs_pair)
        `uvm_error("CDR_HS_MUX",
          $sformatf("HS output mismatch mux=%b hs=%b",
          mux_pair,hs_pair))

    end
    else begin

      if(mux_pair!==lsfs_pair)
        `uvm_error("CDR_LSFS_MUX",
          $sformatf("LS/FS output mismatch mux=%b lsfs=%b",
          mux_pair,lsfs_pair))

    end

    if(mux_strobe_value!==selected_strobe)
      `uvm_error("CDR_MUX_STROBE",
        $sformatf(
        "speed=%0d selected strobe=%0b mux strobe=%0b",
        speed_value,selected_strobe,mux_strobe_value))

    `uvm_info("CDR_MUX_SUMMARY",
      $sformatf(
      "speed=%0d is_hs=%0b hs_en=%0b mux_data=%b mux_strobe=%0b",
      speed_value,is_hs_value,hs_en_value,mux_pair,mux_strobe_value),
      UVM_LOW)

  endtask

  task check_hs_pipeline();

    logic [1:0] hs_pattern[$];

    logic [1:0] previous_pair;
    logic [1:0] meta_pair;
    logic [1:0] ff_pair;
    logic [1:0] hs_pair;
    logic [1:0] mux_pair;

    logic hs_strobe_value;
    logic mux_strobe_value;

    int sample_count;

    hs_pattern.push_back(2'b10);
    hs_pattern.push_back(2'b00);
    hs_pattern.push_back(2'b01);
    hs_pattern.push_back(2'b00);
    hs_pattern.push_back(2'b10);
    hs_pattern.push_back(2'b00);
    hs_pattern.push_back(2'b01);
    hs_pattern.push_back(2'b00);

    previous_pair=2'b00;
    sample_count=0;

    `uvm_info("CDR_HS_PIPELINE",
      "Starting HS two-flop synchronizer and retimer checks",
      UVM_LOW)

    foreach(hs_pattern[i]) begin

      @(negedge vif.clk);
      #1ps;

      vif.analog_dp=hs_pattern[i][1];
      vif.analog_dm=hs_pattern[i][0];

      @(posedge vif.clk);
      #1ps;

      read_cdr_pair(
        hs_dp_meta_path,
        hs_dm_meta_path,
        meta_pair
      );

      read_cdr_pair(
        hs_dp_ff_path,
        hs_dm_ff_path,
        ff_pair
      );

      if(meta_pair!==hs_pattern[i])
        `uvm_error("CDR_HS_META",
          $sformatf(
          "sample=%0d expected meta=%b actual meta=%b",
          i,hs_pattern[i],meta_pair))

      if(ff_pair!==previous_pair)
        `uvm_error("CDR_HS_FF",
          $sformatf(
          "sample=%0d expected FF=%b actual FF=%b",
          i,previous_pair,ff_pair))

      @(negedge vif.clk);
      #1ps;

      read_cdr_pair(
        hs_dp_out_path,
        hs_dm_out_path,
        hs_pair
      );

      read_cdr_pair(
        mux_dp_out_path,
        mux_dm_out_path,
        mux_pair
      );

      read_cdr_bit(hs_strobe_path,hs_strobe_value);
      read_cdr_bit(mux_strobe_path,mux_strobe_value);

      if(hs_pair!==previous_pair)
        `uvm_error("CDR_HS_RETIME",
          $sformatf(
          "sample=%0d expected retimed=%b actual=%b",
          i,previous_pair,hs_pair))

      if(hs_strobe_value!==1'b1)
        `uvm_error("CDR_HS_STROBE",
          $sformatf("HS strobe missing at sample=%0d",i))

      if(mux_pair!==hs_pair)
        `uvm_error("CDR_HS_MUX",
          $sformatf(
          "sample=%0d hs=%b mux=%b",
          i,hs_pair,mux_pair))

      if(mux_strobe_value!==1'b1)
        `uvm_error("CDR_MUX_STROBE",
          "Top-level HS mux strobe is not high")

      `uvm_info("CDR_HS_SAMPLE",
        $sformatf(
        "sample=%0d input=%b meta=%b ff=%b retimed=%b",
        i,hs_pattern[i],meta_pair,ff_pair,hs_pair),
        UVM_MEDIUM)

      previous_pair=hs_pattern[i];
      sample_count++;

    end

    `uvm_info("CDR_HS_PIPELINE_SUMMARY",
      $sformatf("HS pipeline samples checked=%0d",sample_count),
      UVM_LOW)

  endtask

  task run_phase(uvm_phase phase);

    int next_speed[6];

    phase.raise_objection(this);

    initialize();

    load_cdr_paths();

    next_speed[0]=1;
    next_speed[1]=0;
    next_speed[2]=2;
    next_speed[3]=1;
    next_speed[4]=2;
    next_speed[5]=0;

    `uvm_info("CDR_MUX_TEST",
      "Initializing LS mode",UVM_LOW)

    select_speed_idle(0);
    check_mux_selection(0);

    `uvm_info("CDR_MUX_TEST",
      "Checking all six legal speed transitions",UVM_LOW)

    for(int i=0;i<6;i++) begin

      `uvm_info("CDR_SPEED_TRANSITION",
        $sformatf("Transition %0d: speed=%0d",
        i,next_speed[i]),UVM_LOW)

      select_speed_idle(next_speed[i]);

      check_mux_selection(next_speed[i]);

    end

    `uvm_info("CDR_MUX_TEST",
      "Checking HS retimer synchronizer and falling-edge output",
      UVM_LOW)

    select_speed_idle(2);

    check_mux_selection(2);

    check_hs_pipeline();

    `uvm_info("CDR_HS_MUX_DONE",
      "HS retimer and output mux checks completed",UVM_LOW)

    phase.drop_objection(this);

  endtask

endclass
