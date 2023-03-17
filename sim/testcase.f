# USB 2.0 PHY UVM testcase list - audited against current ZIP source
# Source of truth: `uvm_component_utils` registrations included by env/usb_tb_pkg.sv
# Format: <registered_test_class> <repeat_count> <speed_profile>
# Profiles consumed by sim/MC_regression.py: ALL, LS_FS, HS, MIXED.
# ALL=USB_SPEED 0,1,2; LS_FS=0,1; HS=2; MIXED=one run with initial USB_SPEED=1
# MIXED tests change speed/capability internally and perform reset/reconnect as coded.
# usb_phy_tx_data_rate_clk_test requires the regression script to add the role-specific
# +USB_DEVICE_CLASS argument for each speed (LS_ONLY/FS_ONLY/HS_CAPABLE).
# PHY-15 is absent in source traceability. PHY-22..25 legacy gap tests are excluded.
# This file establishes factory registration/source inventory only; it does NOT imply
# compile, simulation pass, protocol completeness, or coverage closure.
#
# Excluded from normal regression:
# usb_phy_hs_reset_chirp_gap_test (legacy PHY-22 gap test)
# usb_phy_suspend_resume_gap_test (legacy PHY-23 gap test)
# usb_phy_port_detect_gap_test (legacy PHY-24 gap test)
# usb_phy_testmode_hub_gap_test (legacy PHY-25; implementation intentionally UVM_FATAL)
#
# Registered runnable tests: 75

# --- PHY ---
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
usb_phy_rx_elastic_flow_test                         1 ALL
usb_phy_rx_elastic_overflow_test                     1 ALL
usb_phy_full_path_speed_test                         1 ALL
usb_phy_tx_random_traffic_test                       1 MIXED
usb_phy_rx_random_packet_test                        1 MIXED
usb_phy_rx_random_fault_recovery_test                1 MIXED
usb_phy_cdr_random_timing_test                       1 MIXED
usb_phy_elastic_random_stress_test                   1 MIXED
usb_phy_mixed_path_random_regression_test            1 MIXED
usb_phy_rx_encoding_error_test                       1 ALL
usb_phy_rx_line_reset_error_test                     1 ALL
usb_phy_rx_buffer_error_test                         1 ALL
usb_phy_tx_data_rate_clk_test                        1 ALL
usb_phy_tx_line_integrity_test                       1 ALL
usb_phy_tx_inter_packet_gap_test                     1 ALL
usb_phy_tx_max_length_test                           1 ALL
usb_phy_tx_sie_contract_violation_test               1 ALL
usb_phy_tx_latency_phase_test                        1 ALL
# --- CTRL ---
usb_phy_attach_chirp_integration_test                1 ALL
usb_phy_suspend_resume_wakeup_test                   1 ALL
usb_phy_hs_test_modes_test                           1 HS
usb_phy_control_rx_drain_test                        1 LS_FS
usb_phy_bus_idle_test                                1 ALL
usb_phy_testmode_control_corner_test                 1 LS_FS
# --- SUPPLEMENTAL ---
usb_phy_cdr_edge_jitter_characterization_test        1 ALL
usb_phy_cdr_first_strobe_alignment_test              1 LS_FS
usb_phy_cdr_hs_retimer_mux_test                      1 HS
usb_phy_cdr_out_of_range_test                        1 ALL
usb_phy_cdr_sample_cadence_test                      1 ALL
usb_phy_cdr_timing_boundary_test                     1 LS_FS
usb_phy_cdr_v8_rate_phase_test                       1 ALL
usb_phy_hs_eop_sof_matrix_test                       1 HS
usb_phy_mixed_fault_recovery_test                    1 MIXED
usb_phy_mixed_smoke_test                             1 ALL
usb_phy_random_recovery_matrix_test                  1 MIXED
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

