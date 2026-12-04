/// ReluPlantAPI paths (relative to `AppConfig.apiUrl`, i.e. `/api/v1`). Keep endpoint strings here, not in widgets.
abstract final class Endpoints {
  // authentication and session
  static const login = '/auth/login';
  static const refresh = '/auth/refresh';
  static const logout = '/auth/logout';
  static const changePassword = '/auth/password';
  static const me = '/auth/me';
  static const navigation = '/me/navigation';
  static const profile = '/me';
  static const contacts = '/me/contacts';
  static const pushTokens = '/me/push-tokens';

  // inbox (socket paths go through AppConfig.socketUrl)
  static const inbox = '/inbox';
  static const inboxUnread = '/inbox/unread-count';
  static const inboxSocket = '/inbox/ws';
  static const adminInbox = '/admin/inbox';
  static const adminInboxSocket = '/admin/inbox/ws';

  // organization application
  static const orgDashboard = '/org/dashboard/summary';
  static const orgDevices = '/org/devices';
  static String orgDevice(String id) => '/org/devices/$id';
  static const orgAlerts = '/org/alerts';
  static const orgHealthDevices = '/org/health/devices';
  static const orgLogs = '/org/logs';
  static const orgMaintenance = '/org/maintenance';
  static const orgReports = '/org/reports';
  static const orgMembers = '/org/members';

  // Super Admin console
  static const adminDashboard = '/admin/dashboard/summary';
  static const platformReadiness = '/admin/platform/readiness';
  static const organizations = '/admin/organizations';
  static String organizationReadiness(String id) => '/admin/organizations/$id/readiness';
  static const deviceTypes = '/admin/device-types';
  static String deviceTypeReadiness(String id) => '/admin/device-types/$id/readiness';
  static String deviceTypeExport(String id) => '/admin/device-types/$id/export';
  static const deviceTypeImport = '/admin/device-types/import';
  static String deviceCommissioning(String id) => '/admin/devices/$id/commissioning';
  static const alertTypes = '/admin/alert-types';
  static String alertTypeReadiness(String id) => '/admin/alert-types/$id/readiness';
  static const ruleSetImport = '/admin/rule-sets/import';
  static const settings = '/admin/settings';
}
