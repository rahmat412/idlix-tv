import '../util/json.dart';
import '../util/text.dart';

class UserPlan {
  const UserPlan({this.name = '', this.type = '', this.quality = ''});
  factory UserPlan.fromJson(Json j) => UserPlan(
    name: asString(j['name']),
    type: asString(j['type']),
    quality: asString(j['quality']),
  );
  final String name, type, quality;
  Json toJson() => {'name': name, 'type': type, 'quality': quality};
}

class IdlixUser {
  const IdlixUser({
    this.id = '',
    this.username = '',
    this.email,
    this.displayName,
    this.avatar,
    this.role = 'user',
    this.isPremium,
    this.tier,
    this.planExpiresAt,
    this.plan,
    this.subscriptionTier,
    this.subscriptionStatus,
    this.subscriptionExpiresAt,
  });
  factory IdlixUser.fromJson(Json j) {
    final plan = asMap(j['plan']);
    final sub = asMap(j['subscription']) ?? const {};
    return IdlixUser(
      id: asString(j['id']),
      username: asString(j['username']),
      email: asStringOrNull(j['email']),
      displayName: asStringOrNull(j['displayName']),
      avatar: asStringOrNull(j['avatar']),
      role: asString(j['role'], 'user'),
      isPremium: asBoolOrNull(j['isPremium']),
      tier: asStringOrNull(j['tier']),
      planExpiresAt: asStringOrNull(j['planExpiresAt']),
      plan: plan == null ? null : UserPlan.fromJson(plan),
      subscriptionTier: asStringOrNull(sub['tier']),
      subscriptionStatus: asStringOrNull(sub['status']),
      subscriptionExpiresAt: asStringOrNull(sub['expiresAt']),
    );
  }

  final String id, username, role;
  final String? email, displayName, avatar, tier, planExpiresAt;
  final String? subscriptionTier, subscriptionStatus, subscriptionExpiresAt;
  final bool? isPremium;
  final UserPlan? plan;

  Json toJson() => withoutNulls({
    'id': id,
    'username': username,
    'email': email,
    'displayName': displayName,
    'avatar': avatar,
    'role': role,
    'isPremium': isPremium,
    'tier': tier,
    'planExpiresAt': planExpiresAt,
    'plan': plan?.toJson(),
    'subscription': withoutNulls({
      'tier': subscriptionTier,
      'status': subscriptionStatus,
      'expiresAt': subscriptionExpiresAt,
    }),
  });

  String get effectiveName =>
      displayName.orNull ??
      username.orNull ??
      email?.substringBefore('@').orNull ??
      'IDLIX User';

  bool get isSubscriberOrPremium =>
      isPremium == true ||
      const {'admin', 'moderator'}.contains(role.toLowerCase()) ||
      subscriptionStatus?.toLowerCase() == 'active' ||
      (plan != null && plan!.type.isNotBlank && plan!.type.toLowerCase() != 'free') ||
      const {'premium', 'plus', 'subscriber'}.contains(tier?.toLowerCase());

  String? get planDisplayLabel {
    final name = plan?.name.orNull;
    if (name == null) return null;
    final quality = plan!.quality.orNull;
    return quality == null ? name : '$name • $quality';
  }
}

class AuthSession {
  const AuthSession({
    this.sessionHandle = '',
    this.status = 'active',
    this.isCurrent = false,
    this.lastRefreshedAt,
    this.surface,
    this.os,
    this.browser,
    this.appVersion,
  });
  factory AuthSession.fromJson(Json j) {
    final c = asMap(j['client']) ?? const {};
    return AuthSession(
      sessionHandle: asString(j['sessionHandle']),
      status: asString(j['status'], 'active'),
      isCurrent: asBool(j['isCurrent']),
      lastRefreshedAt: asStringOrNull(j['lastRefreshedAt']),
      surface: asStringOrNull(c['surface']),
      os: asStringOrNull(c['os']),
      browser: asStringOrNull(c['browser']),
      appVersion: asStringOrNull(c['appVersion']),
    );
  }
  final String sessionHandle, status;
  final bool isCurrent;
  final String? lastRefreshedAt, surface, os, browser, appVersion;

  String get displayLabel {
    final parts = [
      if (surface.isNotBlank) surface![0].toUpperCase() + surface!.substring(1),
      if (os.isNotBlank) os!,
      if (browser.isNotBlank) browser!,
      if (appVersion.isNotBlank) 'v$appVersion',
    ];
    return parts.isEmpty ? 'Device Session' : parts.join(' • ');
  }
}

sealed class LoginResult {
  const LoginResult();
}

class LoginSuccess extends LoginResult {
  const LoginSuccess(this.user);
  final IdlixUser user;
}

class LoginDeviceLimit extends LoginResult {
  const LoginDeviceLimit(this.limit, this.currentCount);
  final int limit, currentCount;
}

class LoginError extends LoginResult {
  const LoginError(this.message, {this.code, this.retryAfter});
  final String message;
  final String? code;
  final int? retryAfter;
}
