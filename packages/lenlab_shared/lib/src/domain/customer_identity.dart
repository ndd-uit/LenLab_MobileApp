/// Identity and optional in-memory API credential for the current session.
class CustomerIdentity {
  const CustomerIdentity({
    required this.id,
    required this.name,
    this.email = '',
    this.phone = '',
    this.accessToken,
    this.hasPassword = true,
  });
  final String id, name, email, phone;
  final String? accessToken;
  final bool hasPassword;
}

/// Identifies one local session, including a Guest session.
class CustomerSessionStamp {
  const CustomerSessionStamp({required this.userId, required this.generation});
  final String? userId;
  final int generation;
}
