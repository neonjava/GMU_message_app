import 'json.dart';

class User {
  const User({
    required this.id,
    required this.username,
    required this.displayName,
    this.department = '',
    this.about = '',
    this.colour = 0,
    this.lastSeenAt,
    this.isDeleted = false,
  });

  factory User.fromJson(Json json) => User(
    id: json.read('id'),
    username: json.read('username'),
    displayName: json.read('displayName'),
    department: json.read('department'),
    about: json.read('about'),
    colour: json.read('colour'),
    lastSeenAt: json.readTimeOrNull('lastSeenAt'),
    isDeleted: json['isDeleted'] == true,
  );

  final String id;
  final String username;
  final String displayName;
  final String department;
  final String about;

  /// Index into the app's avatar palette.
  final int colour;

  /// When the user last closed their final connection.
  final DateTime? lastSeenAt;
  final bool isDeleted;

  User copyWith({DateTime? lastSeenAt}) => User(
    id: id,
    username: username,
    displayName: displayName,
    department: department,
    about: about,
    colour: colour,
    lastSeenAt: lastSeenAt ?? this.lastSeenAt,
    isDeleted: isDeleted,
  );

  Json toJson() => {
    'id': id,
    'username': username,
    'displayName': displayName,
    'department': department,
    'about': about,
    'colour': colour,
    'lastSeenAt': encodeTime(lastSeenAt),
    if (isDeleted) 'isDeleted': true,
  };
}

/// Returned by sign up and sign in. The token is shown once and only its
/// hash is stored by the server.
class AuthSession {
  const AuthSession({required this.token, required this.user});

  factory AuthSession.fromJson(Json json) => AuthSession(
    token: json.read('token'),
    user: User.fromJson(json.read('user')),
  );

  final String token;
  final User user;

  Json toJson() => {'token': token, 'user': user.toJson()};
}
