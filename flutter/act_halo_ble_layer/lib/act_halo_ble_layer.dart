// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

library;

export 'package:uuid/uuid.dart' show UuidValue;

export 'src/characteristics/abstract_halo_characteristic.dart';
export 'src/characteristics/char_a_attr_notify.dart';
export 'src/characteristics/char_b_attr_cmd.dart';
export 'src/characteristics/char_c_attr_tmp.dart';
export 'src/characteristics/char_d_inst_notify.dart';
export 'src/characteristics/char_e_inst_cmd.dart';
export 'src/characteristics/char_f_inst_tmp.dart';
export 'src/characteristics/char_g_record_notify.dart';
export 'src/characteristics/char_h_record_cmd.dart';
export 'src/characteristics/char_i_record_tmp.dart';
export 'src/characteristics/char_j_request_to_device_cmd.dart';
export 'src/characteristics/char_k_request_to_device_tmp.dart';
export 'src/characteristics/char_l_request_to_client_cmd.dart';
export 'src/characteristics/char_m_request_to_client_tmp.dart';
export 'src/characteristics/mix_char_notification.dart';
export 'src/characteristics/response_waiter.dart';
export 'src/halo_ble_companion.dart';
export 'src/halo_ble_config.dart';
export 'src/halo_ble_hardware.dart';
