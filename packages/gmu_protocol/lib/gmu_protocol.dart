/// The contract between the app and the server.
///
/// Both sides import this package, so a field cannot be renamed on one side
/// and forgotten on the other: the build breaks instead.
library;

export 'src/api_error.dart';
export 'src/conversation.dart';
export 'src/events.dart';
export 'src/limits.dart';
export 'src/message.dart';
export 'src/sync.dart';
export 'src/user.dart';
