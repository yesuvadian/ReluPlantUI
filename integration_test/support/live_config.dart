// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
/// Live settings, passed with --dart-define. Nothing is hard-coded: the password lives in the API's .env.
const liveApi = String.fromEnvironment('LIVE_API', defaultValue: 'http://127.0.0.1:8010');
const livePassword = String.fromEnvironment('LIVE_PASSWORD');
const liveEmail = String.fromEnvironment('LIVE_EMAIL', defaultValue: 'dev.author@demo.local');
