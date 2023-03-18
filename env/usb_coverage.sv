`uvm_analysis_imp_decl(_cov_tx)
`uvm_analysis_imp_decl(_cov_rx)
`uvm_analysis_imp_decl(_cov_rx_stim)
`uvm_analysis_imp_decl(_cov_wire)

// ============================================================================
// USB 2.0 PHY functional coverage
//
// Coverage sources:
//   TX packet       : accepted SIE packet from sie_monitor.tx_ap
//   RX packet       : actual PHY-to-SIE packet from sie_monitor.rx_ap
//   RX stimulus     : packet driven by usb_peer.sent_ap (separate from RX result)
//   TX wire frame   : actual D+/D- samples from usb_wire_monitor.ap
//   TX/RX interface : sampled directly from virtual usb_if
//   CDR             : sampled from the CDR observation taps in usb_if/top_tb
//
// ============================================================================

class usb_coverage extends uvm_component;

  `uvm_component_utils(usb_coverage)

  // Analysis connections.
  uvm_analysis_imp_cov_tx     #(usb_packet,     usb_coverage) tx_imp;
  uvm_analysis_imp_cov_rx     #(usb_packet,     usb_coverage) rx_imp;
  uvm_analysis_imp_cov_rx_stim#(usb_packet,     usb_coverage) rx_stim_imp;
  uvm_analysis_imp_cov_wire   #(usb_wire_frame, usb_coverage) wire_imp;

  virtual usb_if vif;

  // --------------------------------------------------------------------------
  // Packet-level coverage: accepted TX, observed RX, and RX source stimulus.
  // direction: 0=TX accepted, 1=RX observed at SIE, 2=RX stimulus from peer.
  // --------------------------------------------------------------------------

  covergroup packet_cg with function sample(
    int speed,
    int direction,
    int length,
    int sof,
    int pid_class,
    int crc16_status,
    int first_class,
    int last_class,
    int payload_pattern,
    int stuffing_kind,
    int stuffing_count,
    int ones_density,
    int max_ones,
    int transitions,
    int unique_bytes,
    int configured_gap
  );
    option.per_instance = 1;

    cp_speed: coverpoint speed {
      bins ls = {0};
      bins fs = {1};
      bins hs = {2};
    }

    cp_direction: coverpoint direction {
      bins tx_accepted = {0};
      bins rx_observed = {1};
      bins rx_stimulus = {2};
    }

    cp_length: coverpoint length {
      bins empty        = {0};
      bins one_byte     = {1};
      bins two_to_four  = {[2:4]};
      bins five_to_eight= {[5:8]};
      bins nine_to_sixteen = {[9:16]};
      bins seventeen_to_64 = {[17:64]};
      bins sixty_five_to_256    = {[65:256]};
      bins two_fifty_seven_to_1024  = {[257:1024]};
      bins above_1024   = {[1025:$]};
    }

    cp_sof: coverpoint sof {
      bins normal_packet = {0};
      bins sof_packet    = {1};
    }

    cp_pid_class: coverpoint pid_class {
      bins not_pid = {0};
      bins out_token = {1};
      bins in_token = {2};
      bins setup_token = {3};
      bins sof_token = {4};
      bins data0 = {5};
      bins data1 = {6};
      bins data2 = {7};
      bins mdata = {8};
      bins ack = {9};
      bins nak = {10};
      bins stall = {11};
      bins nyet = {12};
      bins pre_err = {13};
      bins ping = {14};
      bins split = {15};
      bins reserved = {16};
    }

    cp_crc16_status: coverpoint crc16_status {
      bins not_data_pid = {0};
      bins valid_crc16 = {1};
      bins invalid_crc16 = {2};
      bins data_packet_too_short = {3};
    }

    cp_first_byte: coverpoint first_class {
      bins zero       = {0};
      bins all_ones   = {1};
      bins five_five  = {2};
      bins aa         = {3};
      bins data0_pid  = {4};
      bins other      = {5};
      bins empty      = {6};
    }

    cp_last_byte: coverpoint last_class {
      bins zero       = {0};
      bins all_ones   = {1};
      bins five_five  = {2};
      bins aa         = {3};
      bins data0_pid  = {4};
      bins other      = {5};
      bins empty      = {6};
    }

    cp_payload_pattern: coverpoint payload_pattern {
      bins all_zero       = {0};
      bins all_ones       = {1};
      bins alternating   = {2};
      bins repeated_other= {3};
      bins mixed          = {4};
      bins empty          = {5};
    }

    cp_stuffing_kind: coverpoint stuffing_kind {
      bins no_stuff       = {0};
      bins one_internal   = {1};
      bins multiple       = {2};
      bins trailing_stuff = {3};
    }

    cp_stuffing_count: coverpoint stuffing_count {
      bins none       = {0};
      bins one        = {1};
      bins two_to_three = {[2:3]};
      bins four_to_seven = {[4:7]};
      bins eight_plus = {[8:$]};
    }

    cp_ones_density: coverpoint ones_density {
      bins all_zero = {0};
      bins sparse   = {[1:24]};
      bins low      = {[25:49]};
      bins balanced = {[50:74]};
      bins high     = {[75:99]};
      bins all_one  = {100};
    }

    cp_max_ones: coverpoint max_ones {
      bins none       = {0};
      bins one_two    = {[1:2]};
      bins three_five = {[3:5]};
      bins six_seven  = {[6:7]};
      bins eight_plus = {[8:$]};
    }

    cp_transitions: coverpoint transitions {
      bins none       = {0};
      bins one_to_four= {[1:4]};
      bins five_to_16 = {[5:16]};
      bins seventeen_to_64   = {[17:64]};
      bins above_64   = {[65:$]};
    }

    cp_unique_bytes: coverpoint unique_bytes {
      bins one          = {1};
      bins two          = {2};
      bins three_to_four= {[3:4]};
      bins five_to_16   = {[5:16]};
      bins seventeen_to_64     = {[17:64]};
      bins above_64     = {[65:$]};
      bins empty        = {0};
    }

    cp_configured_gap: coverpoint configured_gap {
      bins no_gap       = {0};
      bins one_to_two   = {1};
      bins three_to_eight = {2};
      bins nine_to_32   = {3};
      bins above_32     = {4};
    }

    x_speed_direction : cross cp_speed, cp_direction;
    x_speed_length    : cross cp_speed, cp_length;
    x_speed_pattern   : cross cp_speed, cp_payload_pattern;
    x_speed_stuffing  : cross cp_speed, cp_stuffing_kind;
    x_direction_sof   : cross cp_direction, cp_sof;
    x_speed_pid       : cross cp_speed, cp_pid_class;
    x_direction_pid   : cross cp_direction, cp_pid_class;
    x_pid_crc16       : cross cp_pid_class, cp_crc16_status {
      ignore_bins non_data_pid_with_crc =
        (binsof(cp_pid_class.not_pid) || binsof(cp_pid_class.out_token) ||
         binsof(cp_pid_class.in_token) || binsof(cp_pid_class.setup_token) ||
         binsof(cp_pid_class.sof_token) || binsof(cp_pid_class.ack) ||
         binsof(cp_pid_class.nak) || binsof(cp_pid_class.stall) ||
         binsof(cp_pid_class.nyet) || binsof(cp_pid_class.pre_err) ||
         binsof(cp_pid_class.ping) || binsof(cp_pid_class.split) ||
         binsof(cp_pid_class.reserved)) &&
        (binsof(cp_crc16_status.valid_crc16) ||
         binsof(cp_crc16_status.invalid_crc16) ||
         binsof(cp_crc16_status.data_packet_too_short));
      ignore_bins data_pid_marked_not_data =
        (binsof(cp_pid_class.data0) || binsof(cp_pid_class.data1) ||
         binsof(cp_pid_class.data2) || binsof(cp_pid_class.mdata)) &&
        binsof(cp_crc16_status.not_data_pid);
    }
    x_first_last      : cross cp_first_byte, cp_last_byte {
      ignore_bins empty_first_nonempty_last = binsof(cp_first_byte.empty) &&
        (binsof(cp_last_byte.zero) || binsof(cp_last_byte.all_ones) ||
         binsof(cp_last_byte.five_five) || binsof(cp_last_byte.aa) ||
         binsof(cp_last_byte.data0_pid) || binsof(cp_last_byte.other));
      ignore_bins nonempty_first_empty_last =
        (binsof(cp_first_byte.zero) || binsof(cp_first_byte.all_ones) ||
         binsof(cp_first_byte.five_five) || binsof(cp_first_byte.aa) ||
         binsof(cp_first_byte.data0_pid) || binsof(cp_first_byte.other)) &&
        binsof(cp_last_byte.empty);
    }
    x_pattern_stuff   : cross cp_payload_pattern, cp_stuffing_kind;
  endgroup

  // --------------------------------------------------------------------------
  // Byte-level coverage: all 256 values, byte position, bit population and
  // transitions. direction values match packet_cg.
  // --------------------------------------------------------------------------

  covergroup byte_cg with function sample(
    int speed,
    int direction,
    int position,
    int byte_value,
    int byte_class,
    int one_count,
    int bit_transitions,
    int nibble_class
  );
    option.per_instance = 1;

    cp_speed: coverpoint speed {
      bins ls = {0}; bins fs = {1}; bins hs = {2};
    }

    cp_direction: coverpoint direction {
      bins tx_accepted = {0};
      bins rx_observed = {1};
      bins rx_stimulus = {2};
    }

    cp_position: coverpoint position {
      bins single = {0};
      bins first  = {1};
      bins middle = {2};
      bins last   = {3};
    }

    // One bin for each byte value, 0x00 through 0xFF.
    cp_byte_value: coverpoint byte_value {
      bins every_byte_value[] = {[0:255]};
    }

    cp_byte_class: coverpoint byte_class {
      bins zero = {0};
      bins ff   = {1};
      bins five_five = {2};
      bins aa   = {3};
      bins data0_pid = {4};
      bins other = {5};
    }

    cp_one_count: coverpoint one_count {
      bins zero_ones = {0};
      bins one_two   = {[1:2]};
      bins three_ones= {3};
      bins four_ones = {4};
      bins five_ones = {5};
      bins six_seven = {[6:7]};
      bins eight_ones= {8};
    }

    cp_bit_transitions: coverpoint bit_transitions {
      bins none = {0};
      bins one_two = {[1:2]};
      bins three_five = {[3:5]};
      bins six_seven = {[6:7]};
    }

    cp_nibble_class: coverpoint nibble_class {
      bins both_zero = {0};
      bins both_f = {1};
      bins equal_nibbles = {2};
      bins five_a_or_a_five = {3};
      bins other = {4};
    }

    x_speed_direction : cross cp_speed, cp_direction;
    x_speed_byte_class: cross cp_speed, cp_byte_class;
    x_position_class  : cross cp_position, cp_byte_class;
    x_byte_population : cross cp_byte_class, cp_one_count {
      ignore_bins zero_with_nonzero = binsof(cp_byte_class.zero) &&
        (binsof(cp_one_count.one_two) || binsof(cp_one_count.three_ones) ||
         binsof(cp_one_count.four_ones) || binsof(cp_one_count.five_ones) ||
         binsof(cp_one_count.six_seven) || binsof(cp_one_count.eight_ones));
      ignore_bins ff_with_non_eight = binsof(cp_byte_class.ff) &&
        (binsof(cp_one_count.zero_ones) || binsof(cp_one_count.one_two) ||
         binsof(cp_one_count.three_ones) || binsof(cp_one_count.four_ones) ||
         binsof(cp_one_count.five_ones) || binsof(cp_one_count.six_seven));
      ignore_bins fixed_four_with_other =
        (binsof(cp_byte_class.five_five) || binsof(cp_byte_class.aa) ||
         binsof(cp_byte_class.data0_pid)) &&
        (binsof(cp_one_count.zero_ones) || binsof(cp_one_count.one_two) ||
         binsof(cp_one_count.three_ones) || binsof(cp_one_count.five_ones) ||
         binsof(cp_one_count.six_seven) || binsof(cp_one_count.eight_ones));
    }
  endgroup

  // TX packet acceptance span, measured from first to last accepted SIE byte.
  covergroup tx_packet_timing_cg with function sample(
    int speed, int length, int span_clocks
  );
    option.per_instance = 1;
    cp_speed: coverpoint speed { bins ls={0}; bins fs={1}; bins hs={2}; }
    cp_length: coverpoint length {
      bins one_byte={1}; bins two_to_four={[2:4]};
      bins five_to_16={[5:16]}; bins seventeen_to_64={[17:64]};
      bins above_64={[65:$]};
    }
    cp_span: coverpoint span_clocks {
      bins zero_or_single={0};
      bins one_to_eight={[1:8]};
      bins nine_to_40={[9:40]};
      bins forty_one_to_320={[41:320]};
      bins above_320={[321:$]};
    }
    x_speed_length: cross cp_speed, cp_length;
    x_speed_span: cross cp_speed, cp_span;
  endgroup

  // RX packet timing is measured from actual PHY-to-SIE packet observations.
  // accept_cycle/last_accept_cycle are stamped by sie_monitor at enabled
  // SIE clock edges; gap_clks is measured from the previous RX EOP.
  covergroup rx_packet_timing_cg with function sample(
    int speed, int length, int span_clocks, int gap_clocks
  );
    option.per_instance = 1;
    cp_speed: coverpoint speed { bins ls={0}; bins fs={1}; bins hs={2}; }
    cp_length: coverpoint length {
      bins one_byte={1}; bins two_to_four={[2:4]};
      bins five_to_16={[5:16]}; bins seventeen_to_64={[17:64]};
      bins above_64={[65:$]};
    }
    cp_span: coverpoint span_clocks {
      bins single_or_zero={0}; bins one_to_eight={[1:8]};
      bins nine_to_40={[9:40]}; bins forty_one_to_320={[41:320]};
      bins above_320={[321:$]};
    }
    cp_gap: coverpoint gap_clocks {
      bins first_packet={0}; bins one_to_eight={[1:8]};
      bins nine_to_39={[9:39]}; bins one_fs_bit={40};
      bins forty_one_to_319={[41:319]}; bins one_ls_bit={320};
      bins above_320={[321:$]};
    }
    x_speed_length: cross cp_speed, cp_length;
    x_speed_gap: cross cp_speed, cp_gap;
  endgroup

  // --------------------------------------------------------------------------
  // TX SIE beat coverage. A sample is taken only at a real enabled handshake.
  // --------------------------------------------------------------------------

  covergroup tx_beat_cg with function sample(
    int speed, int byte_class, int marker, int sof
  );
    option.per_instance = 1;

    cp_speed: coverpoint speed { bins ls={0}; bins fs={1}; bins hs={2}; bins invalid_speed={3}; }
    cp_byte: coverpoint byte_class {
      bins zero={0}; bins ff={1}; bins five_five={2};
      bins aa={3}; bins data0_pid={4}; bins other={5};
    }
    cp_marker: coverpoint marker {
      bins neither={0};
      bins eop_only={1};
      bins sop_only={2};
      bins sop_and_eop={3};
    }
    cp_sof: coverpoint sof { bins normal={0}; bins sof={1}; }
    x_speed_marker: cross cp_speed, cp_marker;
    x_speed_byte  : cross cp_speed, cp_byte;
  endgroup

  covergroup tx_stall_cg with function sample(
    int speed, int byte_class, int marker, int stall_length
  );
    option.per_instance = 1;

    cp_speed: coverpoint speed { bins ls={0}; bins fs={1}; bins hs={2}; }
    cp_byte: coverpoint byte_class {
      bins zero={0}; bins ff={1}; bins five_five={2};
      bins aa={3}; bins data0_pid={4}; bins other={5};
    }
    cp_marker: coverpoint marker {
      bins neither={0}; bins eop_only={1}; bins sop_only={2}; bins both={3};
    }
    cp_stall_length: coverpoint stall_length {
      bins one_enabled_cycle = {1};
      bins short_stall = {[2:4]};
      bins medium_stall = {[5:16]};
      bins long_stall = {[17:64]};
      bins very_long_stall = {[65:$]};
    }
    x_speed_marker: cross cp_speed, cp_marker;
    x_speed_stall_length: cross cp_speed, cp_stall_length;
  endgroup

  covergroup tx_status_cg with function sample(
    int speed, int tx_active, int underrun, int line_class
  );
    option.per_instance = 1;

    cp_speed: coverpoint speed { bins ls={0}; bins fs={1}; bins hs={2}; }
    cp_tx_active: coverpoint tx_active { bins idle={0}; bins active={1}; }
    cp_underrun: coverpoint underrun { bins no_underrun={0}; bins underrun={1}; }
    cp_line: coverpoint line_class {
      bins j={0}; bins k={1}; bins se0={2}; bins se1={3};
    }
    x_speed_underrun: cross cp_speed, cp_underrun;
    x_active_underrun: cross cp_tx_active, cp_underrun;
  endgroup

  // --------------------------------------------------------------------------
  // Actual TX wire frame coverage. Each usb_wire_frame.samples entry is one
  // 480-MHz PHY-clock sample, not one USB bit. The code collapses CPB samples
  // into symbols before counting line transitions and EOP shape.
  // --------------------------------------------------------------------------

  covergroup tx_wire_cg with function sample(
    int speed,
    int symbol_count,
    int transition_count,
    int se0_symbols,
    int se1_symbols,
    int final_line_class,
    int eop_class,
    int sample_alignment
  );
    option.per_instance = 1;

    cp_speed: coverpoint speed { bins ls={0}; bins fs={1}; bins hs={2}; }
    cp_symbol_count: coverpoint symbol_count {
      bins very_short = {[0:16]};
      bins short_frame = {[17:64]};
      bins medium_frame = {[65:512]};
      bins long_frame = {[513:4096]};
      bins very_long = {[4097:$]};
    }
    cp_transitions: coverpoint transition_count {
      bins none={0}; bins one_to_eight={[1:8]};
      bins nine_to_64={[9:64]}; bins sixty_five_to_512={[65:512]};
      bins above_512={[513:$]};
    }
    cp_se0_symbols: coverpoint se0_symbols {
      bins none={0}; bins one_two={[1:2]};
      bins three_to_eight={[3:8]}; bins above_eight={[9:$]};
    }
    cp_se1_symbols: coverpoint se1_symbols {
      bins none={0}; bins observed={[1:$]};
    }
    cp_final_line: coverpoint final_line_class {
      bins j={0}; bins k={1}; bins se0={2}; bins se1={3};
    }
    cp_eop: coverpoint eop_class {
      bins invalid_or_missing={0};
      bins lsfs_se0_se0_j={1};
      bins hs_8_bit_tail={2};
      bins hs_40_bit_tail={3};
    }
    cp_alignment: coverpoint sample_alignment {
      bins aligned={1}; bins non_integer_symbol_width={0};
    }

    x_speed_eop: cross cp_speed, cp_eop {
      ignore_bins ls_hs_eop = binsof(cp_speed.ls) &&
        (binsof(cp_eop.hs_8_bit_tail) || binsof(cp_eop.hs_40_bit_tail));
      ignore_bins fs_hs_eop = binsof(cp_speed.fs) &&
        (binsof(cp_eop.hs_8_bit_tail) || binsof(cp_eop.hs_40_bit_tail));
      ignore_bins hs_lsfs_eop = binsof(cp_speed.hs) &&
        binsof(cp_eop.lsfs_se0_se0_j);
    }
    x_speed_se0: cross cp_speed, cp_se0_symbols;
    x_speed_final_line: cross cp_speed, cp_final_line;
    x_speed_alignment: cross cp_speed, cp_alignment;
  endgroup

  // Independent wire decoder result coverage. The decoder observes only the
  // captured D+/D- frame; it does not consume internal DUT encoded data.
  covergroup tx_wire_decode_cg with function sample(
    int speed, int decode_ok, int decoded_bytes
  );
    option.per_instance = 1;
    cp_speed: coverpoint speed { bins ls={0}; bins fs={1}; bins hs={2}; }
    cp_decode_result: coverpoint decode_ok {
      bins decode_failed={0};
      bins decode_passed={1};
    }
    cp_decoded_bytes: coverpoint decoded_bytes {
      bins none={0}; bins one_to_four={[1:4]};
      bins five_to_16={[5:16]}; bins seventeen_to_64={[17:64]};
      bins above_64={[65:$]};
    }
    x_speed_decode: cross cp_speed, cp_decode_result;
  endgroup

  // Gap between completed TX wire frames, measured at the 480-MHz PHY clock.
  // The first observed frame is recorded in its own bin (-1).
  covergroup tx_wire_gap_cg with function sample(
    int speed, int gap_clocks, int gap_bit_times
  );
    option.per_instance = 1;
    cp_speed: coverpoint speed { bins ls={0}; bins fs={1}; bins hs={2}; }
    cp_gap_clocks: coverpoint gap_clocks {
      bins first_frame={-1};
      bins overlap_or_invalid={-2};
      bins no_gap={0};
      bins one_to_eight={[1:8]};
      bins nine_to_39={[9:39]};
      bins one_fs_bit={40};
      bins forty_one_to_319={[41:319]};
      bins one_ls_bit={320};
      bins above_320={[321:$]};
    }
    cp_gap_bits: coverpoint gap_bit_times {
      bins first_frame={-1};
      bins overlap_or_invalid={-2};
      bins no_gap={0};
      bins one_bit={1};
      bins two_bits={2};
      bins three_to_seven={[3:7]};
      bins eight_to_15={[8:15]};
      bins sixteen_plus={[16:$]};
    }
    x_speed_gap_bits: cross cp_speed, cp_gap_bits;
  endgroup

  // --------------------------------------------------------------------------
  // RX packet/status coverage. rx packet data is sampled from the actual
  // SIE monitor RX analysis port. Status flags are sampled from usb_if.
  // --------------------------------------------------------------------------

  covergroup rx_status_cg with function sample(
    int speed,
    int active,
    int valid,
    int marker,
    int rx_error,
    int stuff_error,
    int align_error,
    int line_error,
    int sync_error,
    int overflow,
    int error_count,
    int bus_reset,
    int line_class,
    int drain
  );
    option.per_instance = 1;

    cp_speed: coverpoint speed { bins ls={0}; bins fs={1}; bins hs={2}; }
    cp_active: coverpoint active { bins inactive={0}; bins active={1}; }
    cp_valid: coverpoint valid { bins invalid={0}; bins valid={1}; }
    cp_marker: coverpoint marker {
      bins no_marker={0}; bins eop_only={1}; bins sop_only={2}; bins sop_eop={3};
    }
    cp_rx_error: coverpoint rx_error { bins clear={0}; bins asserted={1}; }
    cp_stuff_error: coverpoint stuff_error { bins clear={0}; bins asserted={1}; }
    cp_align_error: coverpoint align_error { bins clear={0}; bins asserted={1}; }
    cp_line_error: coverpoint line_error { bins clear={0}; bins asserted={1}; }
    cp_sync_error: coverpoint sync_error { bins clear={0}; bins asserted={1}; }
    cp_overflow: coverpoint overflow { bins clear={0}; bins asserted={1}; }
    cp_error_count: coverpoint error_count {
      bins no_error={0};
      bins one_error={1};
      bins two_errors={2};
      bins three_or_more={[3:6]};
    }
    cp_bus_reset: coverpoint bus_reset { bins no_reset={0}; bins reset={1}; }
    cp_line: coverpoint line_class {
      bins j={0}; bins k={1}; bins se0={2}; bins se1={3};
    }
    cp_drain: coverpoint drain { bins not_draining={0}; bins draining={1}; }

    x_speed_rx_error: cross cp_speed, cp_rx_error;
    x_speed_stuff_error: cross cp_speed, cp_stuff_error;
    x_speed_align_error: cross cp_speed, cp_align_error;
    x_speed_line_error: cross cp_speed, cp_line_error;
    x_speed_sync_error: cross cp_speed, cp_sync_error;
    x_speed_overflow: cross cp_speed, cp_overflow;
    x_active_valid: cross cp_active, cp_valid;
    x_speed_marker: cross cp_speed, cp_marker;
    x_drain_active: cross cp_drain, cp_active;
  endgroup

  // --------------------------------------------------------------------------
  // CDR event coverage. Path encoding: 0=FS/LS only, 1=HS only,
  // 2=neither enabled, 3=both enabled.
  // Strobe-source encoding: 0=none, 1=FS/LS, 2=HS, 3=both.
  // Line class: 0=J, 1=K, 2=SE0, 3=SE1.
  // --------------------------------------------------------------------------

  covergroup cdr_cg with function sample(
    int speed,
    int path,
    int hs_enable,
    int fsls_enable,
    int strobe_source,
    int global_strobe,
    int edge_detect,
    int input_line,
    int output_line,
    int hs_meta,
    int hs_ff,
    int hs_output,
    int fsls_output,
    int mux_match,
    int path_match,
    int line_transition
  );
    option.per_instance = 1;

    cp_speed: coverpoint speed {
      bins ls={0}; bins fs={1}; bins hs={2}; bins invalid_speed={3};
    }
    cp_path: coverpoint path {
      bins fsls_only={0}; bins hs_only={1};
      bins no_path={2}; bins both_paths={3};
    }
    cp_hs_enable: coverpoint hs_enable { bins off={0}; bins on={1}; }
    cp_fsls_enable: coverpoint fsls_enable { bins off={0}; bins on={1}; }
    cp_strobe_source: coverpoint strobe_source {
      bins no_strobe={0}; bins fsls_strobe={1}; bins hs_strobe={2};
      bins both_strobes={3};
    }
    cp_global_strobe: coverpoint global_strobe { bins no={0}; bins yes={1}; }
    cp_edge_detect: coverpoint edge_detect { bins no_edge={0}; bins edge_detected={1}; }
    cp_input_line: coverpoint input_line {
      bins j={0}; bins k={1}; bins se0={2}; bins se1={3};
    }
    cp_output_line: coverpoint output_line {
      bins j={0}; bins k={1}; bins se0={2}; bins se1={3};
    }
    cp_hs_meta: coverpoint hs_meta {
      bins line_00={0}; bins line_01={1}; bins line_10={2}; bins line_11={3};
    }
    cp_hs_ff: coverpoint hs_ff {
      bins line_00={0}; bins line_01={1}; bins line_10={2}; bins line_11={3};
    }
    cp_hs_output: coverpoint hs_output {
      bins line_00={0}; bins line_01={1}; bins line_10={2}; bins line_11={3};
    }
    cp_fsls_output: coverpoint fsls_output {
      bins line_00={0}; bins line_01={1}; bins line_10={2}; bins line_11={3};
    }
    cp_mux_match: coverpoint mux_match { bins mismatch={0}; bins match={1}; }
    cp_path_match: coverpoint path_match { bins mismatch={0}; bins match={1}; }
    cp_line_transition: coverpoint line_transition { bins no_transition={0}; bins transition={1}; }

    x_speed_path: cross cp_speed, cp_path;
    x_speed_strobe: cross cp_speed, cp_strobe_source;
    x_speed_input_line: cross cp_speed, cp_input_line;
    x_speed_output_line: cross cp_speed, cp_output_line;
    x_speed_path_match: cross cp_speed, cp_path_match;
    x_speed_mux_match: cross cp_speed, cp_mux_match;
  endgroup

  // CDR strobe period is measured in 480-MHz PHY clock cycles.
  // Expected nominal intervals: LS=320, FS=40, HS=1.
  covergroup cdr_period_cg with function sample(int speed, int period);
    option.per_instance = 1;

    cp_speed: coverpoint speed { bins ls={0}; bins fs={1}; bins hs={2}; }
    cp_period: coverpoint period {
      bins hs_nominal={1};
      bins fs_near_low={[38:39]};
      bins fs_nominal={40};
      bins fs_near_high={[41:42]};
      bins ls_near_low={[318:319]};
      bins ls_nominal={320};
      bins ls_near_high={[321:322]};
      bins short_out_of_range={[2:37]};
      bins between_fs_ls={[43:317]};
      bins long_out_of_range={[323:$]};
      bins zero_or_invalid={0};
    }
    x_speed_period: cross cp_speed, cp_period {
      ignore_bins ls_non_ls_nominal = binsof(cp_speed.ls) &&
        (binsof(cp_period.hs_nominal) || binsof(cp_period.fs_near_low) ||
         binsof(cp_period.fs_nominal) || binsof(cp_period.fs_near_high));
      ignore_bins fs_non_fs_nominal = binsof(cp_speed.fs) &&
        (binsof(cp_period.hs_nominal) || binsof(cp_period.ls_near_low) ||
         binsof(cp_period.ls_nominal) || binsof(cp_period.ls_near_high));
      ignore_bins hs_non_hs_nominal = binsof(cp_speed.hs) &&
        (binsof(cp_period.fs_near_low) || binsof(cp_period.fs_nominal) ||
         binsof(cp_period.fs_near_high) || binsof(cp_period.ls_near_low) ||
         binsof(cp_period.ls_nominal) || binsof(cp_period.ls_near_high));
    }
  endgroup

  // First CDR strobe latency after an FS/LS edge. Project test-plan targets:
  // FS=21 clocks and LS=161 clocks. Other bins remain visible for debug.
  covergroup cdr_latency_cg with function sample(int speed, int latency);
    option.per_instance = 1;

    cp_speed: coverpoint speed { bins ls={0}; bins fs={1}; }
    cp_latency: coverpoint latency {
      bins no_strobe_timeout={-1};
      bins zero={0};
      bins fs_target={21};
      bins ls_target={161};
      bins short_other={[1:20]};
      bins between_targets={[22:160]};
      bins long_other={[162:4095]};
      bins very_long={[4096:$]};
    }
    x_speed_latency: cross cp_speed, cp_latency {
      ignore_bins fs_ls_target = binsof(cp_speed.fs) && binsof(cp_latency.ls_target);
      ignore_bins ls_fs_target = binsof(cp_speed.ls) && binsof(cp_latency.fs_target);
    }
  endgroup

  covergroup cdr_speed_switch_cg with function sample(
    int old_speed, int new_speed, int new_path
  );
    option.per_instance = 1;

    cp_old_speed: coverpoint old_speed { bins ls={0}; bins fs={1}; bins hs={2}; }
    cp_new_speed: coverpoint new_speed { bins ls={0}; bins fs={1}; bins hs={2}; }
    cp_new_path: coverpoint new_path {
      bins fsls_only={0}; bins hs_only={1}; bins no_path={2}; bins both={3};
    }
    x_speed_transition: cross cp_old_speed, cp_new_speed {
      ignore_bins no_ls_change = binsof(cp_old_speed.ls) && binsof(cp_new_speed.ls);
      ignore_bins no_fs_change = binsof(cp_old_speed.fs) && binsof(cp_new_speed.fs);
      ignore_bins no_hs_change = binsof(cp_old_speed.hs) && binsof(cp_new_speed.hs);
    }
    x_new_speed_path: cross cp_new_speed, cp_new_path;
  endgroup

  covergroup cdr_line_transition_cg with function sample(
    int speed, int old_line, int new_line
  );
    option.per_instance = 1;

    cp_speed: coverpoint speed { bins ls={0}; bins fs={1}; bins hs={2}; }
    cp_old_line: coverpoint old_line {
      bins j={0}; bins k={1}; bins se0={2}; bins se1={3};
    }
    cp_new_line: coverpoint new_line {
      bins j={0}; bins k={1}; bins se0={2}; bins se1={3};
    }
    x_line_transition: cross cp_old_line, cp_new_line;
    x_speed_transition: cross cp_speed, cp_old_line, cp_new_line;
  endgroup

  covergroup cdr_reset_cg with function sample(
    int speed, int output_line, int strobe
  );
    option.per_instance = 1;

    cp_speed: coverpoint speed { bins ls={0}; bins fs={1}; bins hs={2}; bins invalid={3}; }
    cp_output_line: coverpoint output_line {
      bins line_00={0}; bins line_01={1}; bins line_10={2}; bins line_11={3};
    }
    cp_strobe: coverpoint strobe { bins low={0}; bins high={1}; }
    x_speed_reset_line: cross cp_speed, cp_output_line;
  endgroup

  // Detailed FS/LS CDR phase-counter and two-flop synchronizer coverage.
  // These signals are exposed by the corrected usb_if.sv and top_tb.sv.
  covergroup cdr_fsls_phase_cg with function sample(
    int speed,
    int core_en,
    int speed_changed,
    int phase_count,
    int osr,
    int phase_valid,
    int sample_enable,
    int input_line,
    int meta_line,
    int ff_line,
    int sync_line,
    int edge_detect,
    int strobe
  );
    option.per_instance = 1;

    cp_speed: coverpoint speed { bins ls={0}; bins fs={1}; }
    cp_core_en: coverpoint core_en { bins disabled={0}; bins enabled={1}; }
    cp_speed_changed: coverpoint speed_changed { bins stable={0}; bins changed={1}; }
    cp_phase_count: coverpoint phase_count {
      bins every_phase_value[] = {[0:319]};
      bins out_of_range = {[320:511]};
    }
    cp_osr: coverpoint osr {
      bins fs_osr={40};
      bins ls_osr={320};
    }
    cp_phase_valid: coverpoint phase_valid { bins invalid={0}; bins valid={1}; }
    cp_sample_enable: coverpoint sample_enable { bins no_sample={0}; bins sample={1}; }
    cp_input_line: coverpoint input_line {
      bins line_00={0}; bins line_01={1}; bins line_10={2}; bins line_11={3};
    }
    cp_meta_line: coverpoint meta_line {
      bins line_00={0}; bins line_01={1}; bins line_10={2}; bins line_11={3};
    }
    cp_ff_line: coverpoint ff_line {
      bins line_00={0}; bins line_01={1}; bins line_10={2}; bins line_11={3};
    }
    cp_sync_line: coverpoint sync_line {
      bins line_00={0}; bins line_01={1}; bins line_10={2}; bins line_11={3};
    }
    cp_edge_detect: coverpoint edge_detect { bins no_edge={0}; bins edge_detected={1}; }
    cp_strobe: coverpoint strobe { bins no_strobe={0}; bins strobe={1}; }

    x_speed_phase: cross cp_speed, cp_phase_count {
      // FS has 40 phase positions (0..39); LS has 320 (0..319).
      ignore_bins fs_phase_out_of_range =
        binsof(cp_speed.fs) && binsof(cp_phase_count) intersect {[40:319]};
    }
    x_speed_osr: cross cp_speed, cp_osr {
      ignore_bins fs_with_ls_osr = binsof(cp_speed.fs) && binsof(cp_osr.ls_osr);
      ignore_bins ls_with_fs_osr = binsof(cp_speed.ls) && binsof(cp_osr.fs_osr);
    }
    x_speed_valid: cross cp_speed, cp_phase_valid;
    x_speed_sample: cross cp_speed, cp_sample_enable;
    x_speed_core: cross cp_speed, cp_core_en;
    x_speed_sync: cross cp_speed, cp_sync_line;
  endgroup

  // CDR monitor state.
  int cdr_cycle_count;
  int previous_speed;
  int previous_strobe_cycle;
  int pending_edge_cycle;
  logic [1:0] previous_input_line;
  bit have_previous_speed;
  bit have_previous_strobe;
  bit have_previous_input_line;
  bit edge_waiting_for_strobe;
  bit reset_seen;
  bit hs_strobe_sampled;
  logic [1:0] previous_hs_meta;
  logic [1:0] previous_hs_ff;
  logic [1:0] previous_hs_out;
  bit have_previous_hs_stages;
  longint unsigned last_tx_wire_end_cycle;
  bit have_last_tx_wire_frame;

  // --------------------------------------------------------------------------
  // Constructor and build phase.
  // --------------------------------------------------------------------------

  function new(string name, uvm_component parent);
    super.new(name, parent);

    tx_imp      = new("tx_imp", this);
    rx_imp      = new("rx_imp", this);
    rx_stim_imp = new("rx_stim_imp", this);
    wire_imp    = new("wire_imp", this);

    packet_cg             = new();
    byte_cg               = new();
    tx_packet_timing_cg   = new();
    rx_packet_timing_cg   = new();
    tx_beat_cg            = new();
    tx_stall_cg           = new();
    tx_status_cg          = new();
    tx_wire_cg            = new();
    tx_wire_decode_cg     = new();
    tx_wire_gap_cg        = new();
    rx_status_cg          = new();
    cdr_cg                = new();
    cdr_period_cg         = new();
    cdr_latency_cg        = new();
    cdr_speed_switch_cg   = new();
    cdr_line_transition_cg= new();
    cdr_reset_cg          = new();
    cdr_fsls_phase_cg     = new();

    cdr_cycle_count = 0;
    previous_speed = -1;
    previous_strobe_cycle = 0;
    pending_edge_cycle = 0;
    previous_input_line = 2'bxx;
    have_previous_speed = 0;
    have_previous_strobe = 0;
    have_previous_input_line = 0;
    edge_waiting_for_strobe = 0;
    reset_seen = 0;
    hs_strobe_sampled = 0;
    previous_hs_meta = 2'bxx;
    previous_hs_ff = 2'bxx;
    previous_hs_out = 2'bxx;
    have_previous_hs_stages = 0;
    last_tx_wire_end_cycle = 0;
    have_last_tx_wire_frame = 0;
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);

    if (!uvm_config_db#(virtual usb_if)::get(this, "", "vif", vif)) begin
      `uvm_fatal("NOVIF", "usb_coverage has no virtual usb_if")
    end
  endfunction

  // --------------------------------------------------------------------------
  // Classification helpers.
  // --------------------------------------------------------------------------

  function int classify_byte(logic [7:0] value);
    if ($isunknown(value)) return -1;
    case (value)
      8'h00: return 0;
      8'hFF: return 1;
      8'h55: return 2;
      8'hAA: return 3;
      8'hC3: return 4;
      default: return 5;
    endcase
  endfunction

  // The USB PID byte has a four-bit PID followed by its bitwise complement.
  // PID coverage is collected only when this complement relationship is valid;
  // arbitrary raw-byte test packets are classified as not_pid.
  function int classify_pid(usb_packet p);
    logic [3:0] pid;
    if ((p == null) || (p.data.size() == 0)) return 0;
    if ($isunknown(p.data[0])) return -1;
    if (p.data[0][7:4] !== ~p.data[0][3:0]) return 0;
    pid = p.data[0][3:0];
    case (pid)
      4'h1: return 1;  // OUT
      4'h9: return 2;  // IN
      4'hD: return 3;  // SETUP
      4'h5: return 4;  // SOF
      4'h3: return 5;  // DATA0
      4'hB: return 6;  // DATA1
      4'h7: return 7;  // DATA2
      4'hF: return 8;  // MDATA
      4'h2: return 9;  // ACK
      4'hA: return 10; // NAK
      4'hE: return 11; // STALL
      4'h6: return 12; // NYET
      4'hC: return 13; // PRE/ERR
      4'h4: return 14; // PING
      4'h8: return 15; // SPLIT
      default: return 16;
    endcase
  endfunction

  // CRC16 applies to USB data PIDs. The project packet builder uses the same
  // reflected USB CRC16 implementation as the stimulus/reference model.
  // 0=not a recognized data PID, 1=valid, 2=invalid, 3=too short.
  function int classify_crc16(usb_packet p);
    byte unsigned payload[$];
    bit [15:0] expected_crc;
    bit [15:0] actual_crc;
    int pid_class;

    pid_class = classify_pid(p);
    if (pid_class < 0) return -1;
    if ((pid_class != 5) && (pid_class != 6) &&
        (pid_class != 7) && (pid_class != 8))
      return 0;

    if (p.data.size() < 3)
      return 3;

    for (int i = 1; i < (p.data.size() - 2); i++)
      payload.push_back(p.data[i]);

    expected_crc = usb_packet_builder::crc16(payload);
    actual_crc = {p.data[p.data.size()-1], p.data[p.data.size()-2]};

    return (actual_crc === expected_crc) ? 1 : 2;
  endfunction

  function int first_byte_class(usb_packet p);
    if (p.data.size() == 0) return 6;
    return classify_byte(p.data[0]);
  endfunction

  function int last_byte_class(usb_packet p);
    if (p.data.size() == 0) return 6;
    return classify_byte(p.data[p.data.size()-1]);
  endfunction

  function int classify_payload_pattern(usb_packet p);
    bit all_zero;
    bit all_ff;
    bit alternating;
    bit repeated;

    if (p.data.size() == 0) return 5;

    all_zero = 1;
    all_ff = 1;
    alternating = 1;
    repeated = 1;

    foreach (p.data[i]) begin
      if (p.data[i] != 8'h00) all_zero = 0;
      if (p.data[i] != 8'hFF) all_ff = 0;
      if ((p.data[i] != 8'h55) && (p.data[i] != 8'hAA))
        alternating = 0;
      if (i > 0 && p.data[i] != p.data[0]) repeated = 0;
    end

    if (all_zero) return 0;
    if (all_ff) return 1;
    if (alternating) return 2;
    if (repeated) return 3;
    return 4;
  endfunction

  // USB SYNC ends with a one. The first payload bit therefore starts with
  // one consecutive one already present from SYNC. This matches the
  // independent usb_wire_decoder's initial `ones=1` state.
  function int count_payload_stuff_bits(usb_packet p);
    int ones;
    int count;

    ones = 1;
    count = 0;

    foreach (p.data[i]) begin
      for (int b = 0; b < 8; b++) begin
        if (p.data[i][b] === 1'b1) begin
          ones++;
          if (ones == 6) begin
            count++;
            ones = 0; // the inserted stuffed zero resets the run
          end
        end else begin
          ones = 0;
        end
      end
    end

    return count;
  endfunction

  // 0=no stuff, 1=one internal stuff, 2=multiple stuff bits,
  // 3=stuff bit is required immediately after the final payload bit.
  function int classify_stuffing(usb_packet p);
    int ones;
    int count;
    bit trailing;

    ones = 1; // include the final one of SYNC
    count = 0;
    trailing = 0;

    foreach (p.data[i]) begin
      for (int b = 0; b < 8; b++) begin
        if (p.data[i][b] === 1'b1) begin
          ones++;
          if (ones == 6) begin
            count++;
            if ((i == p.data.size()-1) && (b == 7))
              trailing = 1;
            ones = 0;
          end
        end else begin
          ones = 0;
        end
      end
    end

    if (count == 0) return 0;
    if (trailing) return 3;
    if (count == 1) return 1;
    return 2;
  endfunction

  function int payload_ones_density(usb_packet p);
    int ones;
    int total_bits;

    ones = 0;
    total_bits = p.data.size() * 8;
    if (total_bits == 0) return 0;

    foreach (p.data[i]) begin
      for (int b = 0; b < 8; b++)
        if (p.data[i][b] === 1'b1) ones++;
    end

    return (ones * 100) / total_bits;
  endfunction

  function int max_payload_ones_run(usb_packet p);
    int run_length;
    int maximum;

    run_length = 0;
    maximum = 0;
    foreach (p.data[i]) begin
      for (int b = 0; b < 8; b++) begin
        if (p.data[i][b] === 1'b1) begin
          run_length++;
          if (run_length > maximum) maximum = run_length;
        end else begin
          run_length = 0;
        end
      end
    end
    return maximum;
  endfunction

  function int payload_transition_count(usb_packet p);
    int count;
    bit previous_bit;
    bit current_bit;
    bit have_previous;

    count = 0;
    have_previous = 0;
    foreach (p.data[i]) begin
      for (int b = 0; b < 8; b++) begin
        current_bit = p.data[i][b];
        if (have_previous && (current_bit != previous_bit)) count++;
        previous_bit = current_bit;
        have_previous = 1;
      end
    end
    return count;
  endfunction

  function int unique_payload_bytes(usb_packet p);
    bit seen[256];
    int count;
    int value;

    count = 0;
    for (int i = 0; i < 256; i++) seen[i] = 0;

    foreach (p.data[i]) begin
      value = int'(p.data[i]);
      if (!seen[value]) begin
        seen[value] = 1;
        count++;
      end
    end
    return count;
  endfunction

  function int gap_bucket(int gap_clks);
    if (gap_clks <= 0) return 0;
    if (gap_clks <= 2) return 1;
    if (gap_clks <= 8) return 2;
    if (gap_clks <= 32) return 3;
    return 4;
  endfunction

  function int byte_one_count(logic [7:0] value);
    int count;
    count = 0;
    for (int b = 0; b < 8; b++)
      if (value[b] === 1'b1) count++;
    return count;
  endfunction

  function int byte_transition_count(logic [7:0] value);
    int count;
    count = 0;
    for (int b = 1; b < 8; b++)
      if (value[b] != value[b-1]) count++;
    return count;
  endfunction

  function int byte_nibble_class(logic [7:0] value);
    if (value == 8'h00) return 0;
    if (value == 8'hFF) return 1;
    if (value[7:4] == value[3:0]) return 2;
    if ((value == 8'h5A) || (value == 8'hA5)) return 3;
    return 4;
  endfunction

  function int byte_position(int index, int length);
    if (length <= 1) return 0;
    if (index == 0) return 1;
    if (index == length-1) return 3;
    return 2;
  endfunction

  function int logic_bit_class(logic value);
    if (value === 1'b0) return 0;
    if (value === 1'b1) return 1;
    return -1;
  endfunction

  function int line_class(int speed, logic [1:0] line_value);
    if ($isunknown(line_value)) return -1;
    if (line_value == 2'b00) return 2; // SE0
    if (line_value == 2'b11) return 3; // SE1

    // In LS, J=DM high and K=DP high. In FS/HS, J=DP high and K=DM high.
    if (speed == 0) begin
      if (line_value == 2'b01) return 0;
      if (line_value == 2'b10) return 1;
    end else begin
      if (line_value == 2'b10) return 0;
      if (line_value == 2'b01) return 1;
    end
    return -1;
  endfunction

  function int cdr_path_class(logic hs_en, logic fsls_en);
    case ({hs_en, fsls_en})
      2'b01: return 0;
      2'b10: return 1;
      2'b00: return 2;
      2'b11: return 3;
      default: return -1;
    endcase
  endfunction

  function int two_bit_line_code(logic [1:0] value);
    if ($isunknown(value)) return -1;
    return int'(value);
  endfunction

  // --------------------------------------------------------------------------
  // Packet sampling entry points.
  // --------------------------------------------------------------------------

  function bit packet_is_known(usb_packet p);
    if (p == null) return 0;
    if ($isunknown(p.speed) || $isunknown(p.sof) || $isunknown(p.gap_clks))
      return 0;
    foreach (p.data[i]) begin
      if ($isunknown(p.data[i])) return 0;
    end
    return 1;
  endfunction

  function void sample_packet(usb_packet p, int direction);
    int length;

    if (!packet_is_known(p)) return;
    length = p.data.size();

    packet_cg.sample(
      int'(p.speed), direction, length, int'(p.sof),
      classify_pid(p), classify_crc16(p),
      first_byte_class(p), last_byte_class(p),
      classify_payload_pattern(p), classify_stuffing(p),
      count_payload_stuff_bits(p), payload_ones_density(p),
      max_payload_ones_run(p), payload_transition_count(p),
      unique_payload_bytes(p), gap_bucket(int'(p.gap_clks))
    );

    foreach (p.data[i]) begin
      byte_cg.sample(
        int'(p.speed), direction, byte_position(i, length),
        int'(p.data[i]), classify_byte(p.data[i]),
        byte_one_count(p.data[i]), byte_transition_count(p.data[i]),
        byte_nibble_class(p.data[i])
      );
    end
  endfunction

  function void write_cov_tx(usb_packet p);
    longint unsigned span;
    sample_packet(p, 0);
    if (packet_is_known(p) && (p.last_accept_cycle >= p.accept_cycle)) begin
      span = p.last_accept_cycle - p.accept_cycle;
      if (span <= 32'h7fffffff)
        tx_packet_timing_cg.sample(int'(p.speed), p.data.size(), int'(span));
    end
  endfunction

  function void write_cov_rx(usb_packet p);
    longint unsigned span;
    sample_packet(p, 1);
    if (packet_is_known(p) && (p.last_accept_cycle >= p.accept_cycle)) begin
      span = p.last_accept_cycle - p.accept_cycle;
      if ((span <= 32'h7fffffff) && (p.gap_clks <= 32'h7fffffff))
        rx_packet_timing_cg.sample(
          int'(p.speed), p.data.size(), int'(span), int'(p.gap_clks)
        );
    end
  endfunction

  function void write_cov_rx_stim(usb_packet p);
    sample_packet(p, 2);
  endfunction

  // --------------------------------------------------------------------------
  // Actual TX wire-frame coverage.
  // --------------------------------------------------------------------------

  function void write_cov_wire(usb_wire_frame f);
    int cpb;
    int symbol_count;
    int transitions;
    int se0_count;
    int se1_count;
    int final_class;
    int eop_class;
    int aligned;
    int tail_run;
    bit wire_has_unknown;
    int gap_clocks;
    int gap_bits;
    logic [1:0] current_symbol;
    logic [1:0] previous_symbol;
    logic [1:0] j_line;
    byte unsigned decoded_bytes[$];
    string decode_message;
    bit sof_inferred;

    if (f == null) return;
    if (f.samples.size() == 0) begin
      tx_wire_cg.sample(int'(f.speed), 0, 0, 0, 0, -1, 0, 0);
      tx_wire_decode_cg.sample(int'(f.speed), 0, 0);
      return;
    end

    cpb = usb_model::clocks_per_bit(f.speed);
    if (have_last_tx_wire_frame) begin
      if (f.start_cycle > last_tx_wire_end_cycle) begin
        gap_clocks = int'(f.start_cycle - last_tx_wire_end_cycle - 1);
        gap_bits = (cpb > 0) ? (gap_clocks / cpb) : -2;
      end else begin
        gap_clocks = -2;
        gap_bits = -2;
      end
    end else begin
      gap_clocks = -1;
      gap_bits = -1;
    end
    tx_wire_gap_cg.sample(int'(f.speed), gap_clocks, gap_bits);
    last_tx_wire_end_cycle = f.end_cycle;
    have_last_tx_wire_frame = 1;

    if (cpb <= 0) begin
      tx_wire_cg.sample(int'(f.speed), 0, 0, 0, 0, 4, 4, 0);
      tx_wire_decode_cg.sample(int'(f.speed), 0, 0);
      return;
    end

    aligned = ((f.samples.size() % cpb) == 0);
    symbol_count = f.samples.size() / cpb;
    transitions = 0;
    se0_count = 0;
    se1_count = 0;
    final_class = -1;
    eop_class = 0;
    wire_has_unknown = 0;
    foreach (f.samples[i]) begin
      if ($isunknown(f.samples[i])) wire_has_unknown = 1;
    end

    if (symbol_count > 0) begin
      previous_symbol = f.samples[0];
      for (int i = 0; i < symbol_count; i++) begin
        current_symbol = f.samples[i*cpb];
        if ($isunknown(current_symbol)) begin
          final_class = -1;
        end else begin
          if (current_symbol == 2'b00) se0_count++;
          if (current_symbol == 2'b11) se1_count++;
          if ((i > 0) && (current_symbol != previous_symbol)) transitions++;
          previous_symbol = current_symbol;
          final_class = line_class(int'(f.speed), current_symbol);
        end

        // Confirm each symbol is stable for its complete PHY-clock interval.
        for (int c = 1; c < cpb; c++) begin
          if (f.samples[(i*cpb)+c] !== current_symbol)
            aligned = 0;
        end
      end

      if ((f.speed == LS) || (f.speed == FS)) begin
        j_line = (f.speed == LS) ? 2'b01 : 2'b10;
        if (symbol_count >= 3) begin
          if ((f.samples[(symbol_count-3)*cpb] === 2'b00) &&
              (f.samples[(symbol_count-2)*cpb] === 2'b00) &&
              (f.samples[(symbol_count-1)*cpb] === j_line))
            eop_class = 1;
        end
      end else if (f.speed == HS) begin
        current_symbol = f.samples[(symbol_count-1)*cpb];
        tail_run = 0;
        for (int i = symbol_count-1; i >= 0; i--) begin
          if (f.samples[i*cpb] === current_symbol)
            tail_run++;
          else
            break;
        end
        if (tail_run == 40) eop_class = 3;
        else if (tail_run == 8) eop_class = 2;
        else eop_class = 0;
      end
    end

    // X/Z-containing wire frames do not contribute to line/EOP bins.
    if (wire_has_unknown) begin
      tx_wire_decode_cg.sample(int'(f.speed), 0, 0);
      return;
    end

    tx_wire_cg.sample(
      int'(f.speed), symbol_count, transitions, se0_count, se1_count,
      final_class, eop_class, aligned
    );

    // The HS EOP run length distinguishes an ordinary 8-bit EOP from the
    // 40-bit SOF EOP. This is inferred from the captured wire samples because
    // usb_wire_frame intentionally carries no SIE-side expected metadata.
    sof_inferred = ((f.speed == HS) && (eop_class == 3));
    decode_message = usb_wire_decoder::decode(f, sof_inferred, decoded_bytes);
    tx_wire_decode_cg.sample(
      int'(f.speed), (decode_message == "") ? 1 : 0, decoded_bytes.size()
    );
  endfunction

  // --------------------------------------------------------------------------
  // TX SIE and PHY status sampling.
  // --------------------------------------------------------------------------

  task sample_tx_interface();
    int speed_value;
    int marker_value;
    int current_tx_active;
    int current_underrun;
    int previous_tx_active;
    int previous_underrun;
    bit stall_active;
    int stall_cycles;
    int stall_speed;
    int stall_byte;
    int stall_marker;

    previous_tx_active = -1;
    previous_underrun = -1;
    stall_active = 0;
    stall_cycles = 0;
    stall_speed = 3;
    stall_byte = 5;
    stall_marker = -1;

    forever begin
      @(posedge vif.clk);
      if (vif.rst_n !== 1'b1) begin
        if (stall_active && (stall_cycles > 0))
          tx_stall_cg.sample(stall_speed, stall_byte, stall_marker, stall_cycles);
        stall_active = 0;
        stall_cycles = 0;
        previous_tx_active = -1;
        previous_underrun = -1;
      end else begin
        if ($isunknown(vif.phy01_selected_speed)) continue;
        speed_value = int'(vif.phy01_selected_speed);
        if ($isunknown({vif.sie_sop, vif.sie_eop}))
          marker_value = -1;
        else
          marker_value = (vif.sie_sop ? 2 : 0) + (vif.sie_eop ? 1 : 0);

        if ((vif.sie_clk_en === 1'b1) &&
            (vif.sie_valid === 1'b1) &&
            (vif.sie_ready === 1'b1)) begin
          tx_beat_cg.sample(
            speed_value, classify_byte(vif.sie_data), marker_value,
            logic_bit_class(vif.sof)
          );
        end

        if (vif.sie_clk_en === 1'b1) begin
          if ((vif.sie_valid === 1'b1) && (vif.sie_ready === 1'b0)) begin
            if (!stall_active) begin
              stall_active = 1;
              stall_cycles = 0;
              stall_speed = speed_value;
              stall_byte = classify_byte(vif.sie_data);
              stall_marker = marker_value;
            end
            stall_cycles++;
          end else if (stall_active) begin
            tx_stall_cg.sample(stall_speed, stall_byte, stall_marker, stall_cycles);
            stall_active = 0;
            stall_cycles = 0;
          end
        end

        current_tx_active = logic_bit_class(vif.tx_valid);
        current_underrun = logic_bit_class(vif.tx_underrun);
        if ((current_tx_active != previous_tx_active) ||
            (current_underrun != previous_underrun)) begin
          tx_status_cg.sample(
            speed_value,
            current_tx_active,
            current_underrun,
            line_class(speed_value, {vif.dp, vif.dm})
          );
          previous_tx_active = current_tx_active;
          previous_underrun = current_underrun;
        end
      end
    end
  endtask

  // --------------------------------------------------------------------------
  // RX status and CDR sampling. Sample at negedge + 1 ps so both positive-edge
  // FS/LS CDR updates and negative-edge HS retimer updates have settled.
  // --------------------------------------------------------------------------

  task sample_rx_and_cdr();
    int speed_value;
    int current_path;
    int strobe_source;
    int mux_match;
    int path_match;
    int current_input_line;
    int current_output_line;
    int status_vector;
    int error_count;
    int rx_marker;
    int strobe_interval;
    int latency;
    bit speed_changed;
    bit input_line_changed;
    bit path_or_strobe_event;
    bit strobe_event;
    int previous_rx_status;
    int previous_rx_active;
    int previous_rx_valid;
    int previous_rx_bus_reset;
    int previous_rx_overflow;
    int previous_rx_drain;
    bit hs_stage_changed;
    logic [1:0] input_line;

    previous_rx_status = -1;
    previous_rx_active = -1;
    previous_rx_valid = -1;
    previous_rx_bus_reset = -1;
    previous_rx_overflow = -1;
    previous_rx_drain = -1;

    forever begin
      @(negedge vif.clk);
      #1ps;
      cdr_cycle_count++;

      if (vif.rst_n !== 1'b1) begin
        if (!reset_seen) begin
          cdr_reset_cg.sample(
            (!$isunknown(vif.phy01_selected_speed)) ? int'(vif.phy01_selected_speed) : -1,
            two_bit_line_code({vif.cdr_dp_out, vif.cdr_dm_out}),
            logic_bit_class(vif.cdr_strobe)
          );
          reset_seen = 1;
        end
        have_previous_speed = 0;
        have_previous_strobe = 0;
        have_previous_input_line = 0;
        edge_waiting_for_strobe = 0;
        hs_strobe_sampled = 0;
        have_previous_hs_stages = 0;
        previous_rx_status = -1;
        previous_rx_active = -1;
        previous_rx_valid = -1;
        previous_rx_bus_reset = -1;
        previous_rx_overflow = -1;
        previous_rx_drain = -1;
      end else begin
        reset_seen = 0;

        if ($isunknown(vif.phy01_selected_speed)) continue;
        speed_value = int'(vif.phy01_selected_speed);
        input_line = {vif.analog_dp, vif.analog_dm};
        current_input_line = line_class(speed_value, input_line);
        current_output_line = line_class(
          speed_value, {vif.cdr_dp_out, vif.cdr_dm_out}
        );

        current_path = cdr_path_class(vif.cdr_hs_en, vif.cdr_fsls_en);
        strobe_source = -1;
        if (!$isunknown({vif.cdr_fsls_strobe, vif.cdr_hs_strobe})) begin
          case ({vif.cdr_hs_strobe, vif.cdr_fsls_strobe})
            2'b00: strobe_source = 0;
            2'b01: strobe_source = 1;
            2'b10: strobe_source = 2;
            2'b11: strobe_source = 3;
          endcase
        end

        if ($isunknown({vif.cdr_dp_out, vif.cdr_dm_out})) begin
          mux_match = -1;
        end else if (vif.cdr_is_hs === 1'b1) begin
          mux_match = ({vif.cdr_dp_out, vif.cdr_dm_out} === vif.cdr_hs_out) ? 1 : 0;
        end else if (vif.cdr_is_hs === 1'b0) begin
          mux_match = ({vif.cdr_dp_out, vif.cdr_dm_out} === vif.cdr_fsls_out) ? 1 : 0;
        end else begin
          mux_match = -1;
        end

        if ($isunknown({vif.phy01_selected_speed, vif.cdr_is_hs,
                        vif.cdr_hs_en, vif.cdr_fsls_en})) begin
          path_match = -1;
        end else if (speed_value == 2) begin
          path_match = ((vif.cdr_is_hs === 1'b1) &&
                        (vif.cdr_hs_en === 1'b1) &&
                        (vif.cdr_fsls_en === 1'b0)) ? 1 : 0;
        end else if ((speed_value == 0) || (speed_value == 1)) begin
          path_match = ((vif.cdr_is_hs === 1'b0) &&
                        (vif.cdr_hs_en === 1'b0) &&
                        (vif.cdr_fsls_en === 1'b1)) ? 1 : 0;
        end else begin
          path_match = -1;
        end

        speed_changed = 0;
        if (!have_previous_speed) begin
          speed_changed = 1;
          previous_speed = speed_value;
          have_previous_speed = 1;
        end else if (speed_value != previous_speed) begin
          speed_changed = 1;
          cdr_speed_switch_cg.sample(previous_speed, speed_value, current_path);
          previous_speed = speed_value;
          have_previous_strobe = 0;
          edge_waiting_for_strobe = 0;
          hs_strobe_sampled = 0;
          have_previous_hs_stages = 0;
        end

        input_line_changed = 0;
        if (!have_previous_input_line) begin
          previous_input_line = input_line;
          have_previous_input_line = 1;
          input_line_changed = 1;
        end else if (input_line !== previous_input_line) begin
          cdr_line_transition_cg.sample(
            speed_value,
            line_class(speed_value, previous_input_line),
            current_input_line
          );
          previous_input_line = input_line;
          input_line_changed = 1;
        end

        // Capture changes through the HS two-flop retimer stages and output.
        hs_stage_changed = 0;
        if (!have_previous_hs_stages) begin
          hs_stage_changed = 1;
          previous_hs_meta = vif.cdr_hs_meta;
          previous_hs_ff = vif.cdr_hs_ff;
          previous_hs_out = vif.cdr_hs_out;
          have_previous_hs_stages = 1;
        end else if ((vif.cdr_hs_meta !== previous_hs_meta) ||
                     (vif.cdr_hs_ff !== previous_hs_ff) ||
                     (vif.cdr_hs_out !== previous_hs_out)) begin
          hs_stage_changed = 1;
          previous_hs_meta = vif.cdr_hs_meta;
          previous_hs_ff = vif.cdr_hs_ff;
          previous_hs_out = vif.cdr_hs_out;
        end

        // First-strobe latency is measured from the FS/LS edge-detect pulse.
        if ((speed_value != 2) && (vif.cdr_edge_detect === 1'b1)) begin
          pending_edge_cycle = cdr_cycle_count;
          edge_waiting_for_strobe = 1;
        end

        strobe_event = 0;
        if (vif.cdr_strobe === 1'b1) begin
          if (speed_value == 2) begin
            // HS CDR holds its strobe high continuously (one sample per
            // 480-MHz bit). Record the nominal one-clock cadence once each
            // time HS mode is entered, avoiding one coverage sample per clk.
            if (!hs_strobe_sampled) begin
              cdr_period_cg.sample(speed_value, 1);
              hs_strobe_sampled = 1;
              strobe_event = 1;
            end
          end else begin
            if (have_previous_strobe) begin
              strobe_interval = cdr_cycle_count - previous_strobe_cycle;
              if (strobe_interval >= 0)
                cdr_period_cg.sample(speed_value, strobe_interval);
            end
            previous_strobe_cycle = cdr_cycle_count;
            have_previous_strobe = 1;
            strobe_event = 1;
          end

          if (edge_waiting_for_strobe &&
              ((speed_value == 0) || (speed_value == 1))) begin
            latency = cdr_cycle_count - pending_edge_cycle;
            if (latency >= 0)
              cdr_latency_cg.sample(speed_value, latency);
            edge_waiting_for_strobe = 0;
          end
        end

        // A missing first strobe is itself a CDR timing outcome. Use a
        // conservative two-bit-period timeout so the expected 21/161-clock
        // first-strobe targets are not prematurely classified as missing.
        if (edge_waiting_for_strobe && (speed_value == 1) &&
            ((cdr_cycle_count - pending_edge_cycle) > 80)) begin
          cdr_latency_cg.sample(speed_value, -1);
          edge_waiting_for_strobe = 0;
        end else if (edge_waiting_for_strobe && (speed_value == 0) &&
                     ((cdr_cycle_count - pending_edge_cycle) > 640)) begin
          cdr_latency_cg.sample(speed_value, -1);
          edge_waiting_for_strobe = 0;
        end

        // Record CDR line/path/strobe state at meaningful events rather than
        // sampling every HS clock while the HS strobe level remains asserted.
        path_or_strobe_event =
          speed_changed || input_line_changed || hs_stage_changed ||
          (vif.cdr_edge_detect === 1'b1) || strobe_event;

        if (path_or_strobe_event) begin
          cdr_cg.sample(
            speed_value,
            current_path,
            logic_bit_class(vif.cdr_hs_en),
            logic_bit_class(vif.cdr_fsls_en),
            strobe_source,
            logic_bit_class(vif.cdr_strobe),
            logic_bit_class(vif.cdr_edge_detect),
            current_input_line,
            current_output_line,
            two_bit_line_code(vif.cdr_hs_meta),
            two_bit_line_code(vif.cdr_hs_ff),
            two_bit_line_code(vif.cdr_hs_out),
            two_bit_line_code(vif.cdr_fsls_out),
            mux_match,
            path_match,
            input_line_changed
          );
        end

        // Full FS/LS CDR phase progression. This samples every 480-MHz clock
        // while the FS/LS CDR core runs, so all phase_count values are visible.
        if (((speed_value == 0) || (speed_value == 1)) &&
            ((vif.cdr_fsls_core_en === 1'b1) ||
             (vif.cdr_fsls_speed_changed === 1'b1))) begin
          cdr_fsls_phase_cg.sample(
            speed_value,
            logic_bit_class(vif.cdr_fsls_core_en),
            logic_bit_class(vif.cdr_fsls_speed_changed),
            $isunknown(vif.cdr_fsls_phase_count) ? -1 : int'(vif.cdr_fsls_phase_count),
            $isunknown(vif.cdr_fsls_osr) ? -1 : int'(vif.cdr_fsls_osr),
            logic_bit_class(vif.cdr_fsls_phase_valid),
            logic_bit_class(vif.cdr_fsls_sample_enable),
            line_class(speed_value, input_line),
            two_bit_line_code(vif.cdr_fsls_meta),
            two_bit_line_code(vif.cdr_fsls_ff),
            two_bit_line_code(vif.cdr_fsls_sync_line),
            logic_bit_class(vif.cdr_edge_detect),
            logic_bit_class(vif.cdr_fsls_strobe)
          );
        end

        // RX output/status coverage. Include clean active/valid cycles and
        // error/reset/overflow events. RX packet payload coverage comes from
        // sie_monitor.rx_ap, not from this per-cycle status sampler.
        // bit 0=combined RxError, 1=stuff, 2=align, 3=line,
        // bit 4=sync, bit 5=elastic-buffer overflow.
        status_vector = 0;
        if ($isunknown({vif.rx_error, vif.rx_stuff_err, vif.rx_align_err,
                        vif.rx_line_err, vif.rx_sync_err, vif.rx_eb_overflow})) begin
          status_vector = 64;
        end else begin
          if (vif.rx_error === 1'b1) status_vector |= 1;
          if (vif.rx_stuff_err === 1'b1) status_vector |= 2;
          if (vif.rx_align_err === 1'b1) status_vector |= 4;
          if (vif.rx_line_err === 1'b1) status_vector |= 8;
          if (vif.rx_sync_err === 1'b1) status_vector |= 16;
          if (vif.rx_eb_overflow === 1'b1) status_vector |= 32;
        end

        if (status_vector == 64) begin
          error_count = -1;
        end else begin
          error_count = 0;
          if (vif.rx_error === 1'b1) error_count++;
          if (vif.rx_stuff_err === 1'b1) error_count++;
          if (vif.rx_align_err === 1'b1) error_count++;
          if (vif.rx_line_err === 1'b1) error_count++;
          if (vif.rx_sync_err === 1'b1) error_count++;
          if (vif.rx_eb_overflow === 1'b1) error_count++;
        end

        if ($isunknown({vif.rx_sop, vif.rx_eop}))
          rx_marker = -1;
        else
          rx_marker = (vif.rx_sop ? 2 : 0) + (vif.rx_eop ? 1 : 0);

        // Sample once per RX byte/marker, active-state boundary or status
        // change. This avoids resampling the same active/error level every
        // PHY clock during a long packet.
        if (((vif.sie_clk_en === 1'b1) &&
             ((vif.rx_valid === 1'b1) ||
              (vif.rx_sop === 1'b1) || (vif.rx_eop === 1'b1))) ||
            (logic_bit_class(vif.rx_valid) != previous_rx_valid) ||
            (logic_bit_class(vif.rx_active) != previous_rx_active) ||
            (status_vector != previous_rx_status) ||
            (logic_bit_class(vif.rx_bus_reset) != previous_rx_bus_reset) ||
            (logic_bit_class(vif.rx_eb_overflow) != previous_rx_overflow) ||
            (logic_bit_class(vif.ctrl_drain) != previous_rx_drain)) begin

          rx_status_cg.sample(
            speed_value,
            logic_bit_class(vif.rx_active),
            logic_bit_class(vif.rx_valid),
            rx_marker,
            logic_bit_class(vif.rx_error),
            logic_bit_class(vif.rx_stuff_err),
            logic_bit_class(vif.rx_align_err),
            logic_bit_class(vif.rx_line_err),
            logic_bit_class(vif.rx_sync_err),
            logic_bit_class(vif.rx_eb_overflow),
            error_count,
            logic_bit_class(vif.rx_bus_reset),
            line_class(speed_value, vif.line_state),
            logic_bit_class(vif.ctrl_drain)
          );
        end

        previous_rx_status = status_vector;
        previous_rx_active = logic_bit_class(vif.rx_active);
        previous_rx_valid = logic_bit_class(vif.rx_valid);
        previous_rx_bus_reset = logic_bit_class(vif.rx_bus_reset);
        previous_rx_overflow = logic_bit_class(vif.rx_eb_overflow);
        previous_rx_drain = logic_bit_class(vif.ctrl_drain);
      end
    end
  endtask

  task run_phase(uvm_phase phase);
    fork
      sample_tx_interface();
      sample_rx_and_cdr();
    join
  endtask

  // --------------------------------------------------------------------------
  // Coverage summary. The detailed bin database remains in Xcelium/IMC.
  // --------------------------------------------------------------------------

  function void report_phase(uvm_phase phase);
    super.report_phase(phase);

    `uvm_info("USB_COV_SUMMARY",
      $sformatf(
        "packet=%0.2f%% byte=%0.2f%% tx_packet_timing=%0.2f%% rx_packet_timing=%0.2f%% tx_beat=%0.2f%% tx_stall=%0.2f%% tx_status=%0.2f%% tx_wire=%0.2f%% tx_wire_decode=%0.2f%% tx_wire_gap=%0.2f%% rx_status=%0.2f%% cdr=%0.2f%% cdr_period=%0.2f%% cdr_latency=%0.2f%% cdr_speed_switch=%0.2f%% cdr_line_transition=%0.2f%% cdr_reset=%0.2f%% cdr_fsls_phase=%0.2f%%",
        packet_cg.get_inst_coverage(),
        byte_cg.get_inst_coverage(),
        tx_packet_timing_cg.get_inst_coverage(),
        rx_packet_timing_cg.get_inst_coverage(),
        tx_beat_cg.get_inst_coverage(),
        tx_stall_cg.get_inst_coverage(),
        tx_status_cg.get_inst_coverage(),
        tx_wire_cg.get_inst_coverage(),
        tx_wire_decode_cg.get_inst_coverage(),
        tx_wire_gap_cg.get_inst_coverage(),
        rx_status_cg.get_inst_coverage(),
        cdr_cg.get_inst_coverage(),
        cdr_period_cg.get_inst_coverage(),
        cdr_latency_cg.get_inst_coverage(),
        cdr_speed_switch_cg.get_inst_coverage(),
        cdr_line_transition_cg.get_inst_coverage(),
        cdr_reset_cg.get_inst_coverage(),
        cdr_fsls_phase_cg.get_inst_coverage()
      ), UVM_LOW)
  endfunction

endclass


