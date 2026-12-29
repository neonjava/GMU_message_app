/// Limits enforced by the server and checked early by the app's forms.
abstract final class Limits {
  static const usernameMin = 3;
  static const usernameMax = 24;
  static const passwordMin = 8;

  /// Hashing cost grows with input, so an unbounded password is a cheap way
  /// to keep the server busy.
  static const passwordMax = 128;
  static const displayNameMax = 40;
  static const departmentMax = 40;
  static const aboutMax = 140;
  static const messageMax = 4000;
  static const groupTitleMax = 60;
  static const groupTopicMax = 200;
  static const groupMembersMax = 256;
  static const attachmentBytesMax = 5 * 1024 * 1024;
  static const pageSize = 40;
  static const colourCount = 8;

  static const editWindow = Duration(minutes: 15);
}

/// The reactions the app offers. The server rejects anything else, so a
/// modified client cannot store arbitrary text as a "reaction".
const allowedReactions = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

/// Each validator returns a message to show, or null when the value is fine.
abstract final class Validate {
  static final _username = RegExp(r'^[a-z0-9_.]+$');

  static String? username(String value) {
    if (value.length < Limits.usernameMin) {
      return 'Use at least ${Limits.usernameMin} characters';
    }
    if (value.length > Limits.usernameMax) {
      return 'Use at most ${Limits.usernameMax} characters';
    }
    if (!_username.hasMatch(value)) {
      return 'Use only small letters, numbers, dots and underscores';
    }
    return null;
  }

  static String? password(String value) {
    if (value.length < Limits.passwordMin) {
      return 'Use at least ${Limits.passwordMin} characters';
    }
    if (value.length > Limits.passwordMax) {
      return 'Use at most ${Limits.passwordMax} characters';
    }
    return null;
  }

  static String? displayName(String value) =>
      _text(value, 'your name', Limits.displayNameMax);

  static String? groupTitle(String value) =>
      _text(value, 'a group name', Limits.groupTitleMax);

  static String? optional(String value, int max) =>
      value.trim().length > max ? 'Use at most $max characters' : null;

  static String? _text(String value, String what, int max) {
    if (value.trim().isEmpty) return 'Enter $what';
    return optional(value, max);
  }
}
