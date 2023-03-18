# USB 2.0 PHY UVM regression list
# Audited against dec_15-main (4).zip and tests (3).zip.
# The tests archive source files are byte-for-byte identical to dec_15-main/tests/*.sv.
#
# Format consumed by sim/MC_regression.py:
#   <registered_test_class> <repeat_count> <speed_profile>
#
# Profiles supported by MC_regression.py:
#   ALL   : run separate LS (USB_SPEED=0), FS (1), and HS-capable (2) simulations.
#   LS_FS : run separate LS and FS simulations.
#   HS    : run one HS-capable simulation (USB_SPEED=2).
#   MIXED : run once with initial USB_SPEED=1; the test selects or changes
#           speed internally during run_phase(). See each test implementation
#           for whether it uses configure_speed() or controlled CDR stimulus.
#
# Source-driven profile notes:
#   usb_phy_rx_random_fault_recovery_test,
#   usb_phy_mixed_path_random_regression_test,
#   usb_phy_mixed_fault_recovery_test, and
#   usb_phy_random_recovery_matrix_test keep device capability fixed per run;
#   they use ALL (separate LS, FS and HS-capable simulations).
#   TX/RX random traffic and elastic stress tests select speed between packets;
#   CDR random timing changes the speed of its external CDR stimulus internally.
#   usb_phy_tx_data_rate_clk_test is handled specially by MC_regression.py, which
#   adds +USB_DEVICE_CLASS=LS_ONLY/FS_ONLY/HS_CAPABLE for each ALL run.
#
# Registered runnable test classes: 76
# Expected regression runs with the profiles below: 208
# Excluded from normal regression:
#   usb_base_test, usb_fault_base (base classes)
#   usb_phy_hs_reset_chirp_gap_test   (legacy PHY-22 gap test)
#   usb_phy_suspend_resume_gap_test   (legacy PHY-23 gap test)
#   usb_phy_port_detect_gap_test      (legacy PHY-24 gap test)
#   usb_phy_testmode_hub_gap_test     (legacy PHY-25; source intentionally calls UVM_FATAL)
# PHY-15 is not present in docs/testplan_traceability.csv.
# This file lists factory-registered tests; it does not claim compile/pass/coverage closure.

# --- PHY plan tests ---
usb_phy_reset_clock_mode_test                        1 ALL
usb_phy_tx_sie_protocol_test                         1 ALL
usb_phy_tx_encoding_test                             1 ALL
usb_phy_tx_eop_packet_test                           1 ALL
usb_phy_cdr_lock_recovery_test                       1 LS_FS
usb_phy_cdr_timing_stress_test                       1 ALL
usb_phy_rx_valid_packet_test                         1 ALL
usb_phy_rx_sync_guard_test                           1 ALL
usb_phy_rx_eop_line_fault_test                       1 ALL
usb_phy_rx_stuff_align_test                          1 ALL
usb_phy_rx_bus_reset_test                            1 ALL
usb_phy_rx_elastic_flow_test                          1 ALL
usb_phy_rx_elastic_overflow_test                     1 ALL
usb_phy_full_path_speed_test                         1 ALL
usb_phy_tx_random_traffic_test                       1 MIXED
usb_phy_rx_random_packet_test                        1 MIXED
usb_phy_rx_random_fault_recovery_test                1 ALL
usb_phy_cdr_random_timing_test                       1 MIXED
usb_phy_elastic_random_stress_test                   1 MIXED
usb_phy_mixed_path_random_regression_test            1 ALL
usb_phy_rx_encoding_error_test                       1 ALL
usb_phy_rx_line_reset_error_test                     1 ALL
usb_phy_rx_buffer_error_test                         1 ALL
usb_phy_tx_data_rate_clk_test                        1 ALL
usb_phy_tx_line_integrity_test                       1 ALL
usb_phy_tx_inter_packet_gap_test                     1 ALL
usb_phy_tx_max_length_test                           1 ALL
usb_phy_tx_sie_contract_violation_test               1 ALL
usb_phy_tx_latency_phase_test                        1 ALL

# --- Focused SIE fault smoke test ---
# Sends 00 (SOP=1,EOP=0), then 55 (SOP=1,EOP=1), checks underrun/idle,
# and sends recovery byte 5A. Separate runs at LS, FS and HS-capable speeds.
usb_phy_tx_unexpected_sop_smoke_test                 1 ALL

# --- Control integration tests ---
usb_phy_attach_chirp_integration_test                 1 ALL
usb_phy_suspend_resume_wakeup_test                   1 ALL
usb_phy_hs_test_modes_test                           1 HS
usb_phy_control_rx_drain_test                        1 LS_FS
usb_phy_bus_idle_test                                1 ALL
usb_phy_testmode_control_corner_test                 1 LS_FS

# --- Supplemental registered tests ---
usb_phy_cdr_edge_jitter_characterization_test        1 ALL
usb_phy_cdr_first_strobe_alignment_test              1 LS_FS
usb_phy_cdr_hs_retimer_mux_test                      1 HS
usb_phy_cdr_out_of_range_test                        1 ALL
usb_phy_cdr_sample_cadence_test                      1 ALL
usb_phy_cdr_timing_boundary_test                     1 LS_FS
usb_phy_cdr_v8_rate_phase_test                       1 ALL
usb_phy_hs_eop_sof_matrix_test                       1 HS
usb_phy_mixed_fault_recovery_test                    1 ALL
usb_phy_mixed_smoke_test                             1 ALL
usb_phy_random_recovery_matrix_test                  1 ALL
usb_phy_reset_clock_mode_v2_test                     1 ALL
usb_phy_reset_inflight_test                          1 ALL
usb_phy_reset_position_phase_cross_test              1 ALL
usb_phy_reset_rx_inflight_test                       1 ALL
usb_phy_rx_byte_exhaustive_test                      1 ALL
usb_phy_rx_dribble_test                              1 LS_FS
usb_phy_rx_fault_recovery_matrix_test                1 ALL
usb_phy_rx_input_phase_sweep_test                    1 ALL
usb_phy_rx_line_fault_matrix_test                    1 ALL
usb_phy_rx_missing_eop_recovery_test                 1 ALL
usb_phy_rx_random_test                               1 ALL
usb_phy_rx_reset_phase_matrix_test                   1 ALL
usb_phy_rx_reset_position_phase_cross_test           1 ALL
usb_phy_rx_stuff_fault_matrix_test                   1 ALL
usb_phy_rx_test                                      1 ALL
usb_phy_rx_zero_byte_test                            1 ALL
usb_phy_sie_phase_matrix_test                        1 ALL
usb_phy_sie_ready_dependent_valid_test               1 ALL
usb_phy_sie_stability_matrix_test                    1 ALL
usb_phy_sie_valid_after_eop_test                     1 ALL
usb_phy_sync_tolerance_matrix_test                   1 ALL
usb_phy_tx_back_to_back_gap_test                     1 ALL
usb_phy_tx_byte_exhaustive_test                      1 ALL
usb_phy_tx_double_sop_test                           1 ALL
usb_phy_tx_no_sop_discard_test                       1 ALL
usb_phy_tx_random_test                               1 ALL
usb_phy_tx_reset_phase_matrix_test                   1 ALL
usb_phy_tx_test                                      1 ALL
usb_phy_tx_underrun_test                             1 ALL


