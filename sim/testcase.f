# ============================================================
# USB 2.0 PHY UVM REGRESSION TEST LIST
#
# Format:
# test_name  repeat_count  speed_profile
#
# Speed profiles:
# ALL   = LS + FS + HS
# LS_FS = LS + FS
# HS    = HS only
# MIXED = Test internally controls speed transitions
#
# USB_SPEED:
# LS = 0
# FS = 1
# HS = 2
#
# PHY-15 intentionally absent.
# ============================================================

# ------------------------------------------------------------
# PHY-01 to PHY-14 : Directed tests
# ------------------------------------------------------------

usb_phy_reset_clock_mode_test             1 ALL
usb_phy_tx_sie_protocol_test              1 ALL
usb_phy_tx_encoding_test                  1 ALL
usb_phy_tx_eop_packet_test                1 ALL
usb_phy_cdr_lock_recovery_test            1 LS_FS
usb_phy_cdr_timing_stress_test            1 LS_FS
usb_phy_rx_valid_packet_test              1 ALL
usb_phy_rx_sync_guard_test                1 ALL
usb_phy_rx_eop_line_fault_test            1 ALL
usb_phy_rx_stuff_align_test               1 ALL
usb_phy_rx_bus_reset_test                 1 ALL
usb_phy_rx_elastic_flow_test              1 ALL
usb_phy_rx_elastic_overflow_test          1 ALL
usb_phy_full_path_speed_test              1 ALL

# ------------------------------------------------------------
# PHY-16 to PHY-21 : Random tests
# ------------------------------------------------------------

usb_phy_tx_random_traffic_test            1 ALL
usb_phy_rx_random_packet_test             1 ALL
usb_phy_rx_random_fault_recovery_test     1 ALL
usb_phy_cdr_random_timing_test            1 LS_FS
usb_phy_elastic_random_stress_test        1 ALL
usb_phy_mixed_path_random_regression_test 1 MIXED

# ------------------------------------------------------------
# PHY-22 to PHY-25 : Integration / feature-gap tests
# ------------------------------------------------------------

usb_phy_hs_reset_chirp_gap_test            1 HS
usb_phy_suspend_resume_gap_test           1 ALL
usb_phy_port_detect_gap_test               1 ALL
usb_phy_testmode_hub_gap_test              1 HS

# ------------------------------------------------------------
# PHY-26 to PHY-34 : TX/RX additional tests
# ------------------------------------------------------------

usb_phy_rx_encoding_error_test             1 ALL
usb_phy_rx_line_reset_error_test           1 ALL
usb_phy_rx_buffer_error_test               1 ALL
usb_phy_tx_data_rate_clk_test              1 ALL
usb_phy_tx_line_integrity_test              1 ALL
usb_phy_tx_inter_packet_gap_test           1 ALL
usb_phy_tx_max_length_test                 1 ALL
usb_phy_tx_sie_contract_violation_test     1 ALL
usb_phy_tx_latency_phase_test              1 ALL

# ------------------------------------------------------------
# PHY-45 to PHY-50 : Additional CDR and interface tests
# ------------------------------------------------------------

usb_phy_cdr_first_strobe_alignment_test    1 LS_FS
usb_phy_cdr_timing_boundary_test           1 LS_FS
usb_phy_cdr_hs_retimer_mux_test             1 HS
usb_phy_bus_idle_status_timing_test         1 ALL
usb_phy_test_mode_active_selector_width_test 1 ALL
usb_phy_test_mode_ls_fs_ignore_test         1 LS_FS
