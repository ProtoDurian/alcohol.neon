/// The username rules new users see: 3–20 letters (A–Z, a–z), numbers or
/// `_`, not starting with a number. Case is kept, so `Sam` and `sam` differ.
///
/// Returns the message to show under the field, or null when [name] is valid.
/// An empty [name] has no message; Continue just stays off.
String? usernameProblem(String name) {
  if (name.isEmpty) return null;
  if (RegExp(r'^[0-9]').hasMatch(name)) return 'Start with a letter or _.';
  if (RegExp(r'[^A-Za-z0-9_]').hasMatch(name)) {
    return 'Use letters, numbers or _ only.';
  }
  if (name.length > 20) return 'Use 20 characters or fewer.';
  if (name.length < 3) return 'Use at least 3 characters.';
  return null;
}

/// Whether [name] may be saved.
bool isValidUsername(String name) =>
    name.isNotEmpty && usernameProblem(name) == null;
