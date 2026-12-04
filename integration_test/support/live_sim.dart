// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'dart:convert';
import 'dart:io';

/// The simulator's plant: an organization admin created by `iot-simulator run`. The credentials are read from the
/// simulator's own secrets file at run time and passed with --dart-define; they are never written into the report.
const simEmail = String.fromEnvironment('SIM_EMAIL');
const simPassword = String.fromEnvironment('SIM_PASSWORD');
bool get hasSimPlant => simEmail.isNotEmpty && simPassword.isNotEmpty;

/// Used only by tooling that prepares --dart-define values.
Map<String, dynamic> readSimState(String path) => jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
