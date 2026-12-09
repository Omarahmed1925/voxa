/// Backend error codes (`{code, message, timestamp}`) the app reacts to, and
/// the text shown for each. Logic compares codes; users only see these texts.
class ApiErrorCodes {
  const ApiErrorCodes._();

  static const String validationError = 'VALIDATION_ERROR';
  static const String emailTaken = 'EMAIL_TAKEN';
  static const String invalidCredentials = 'INVALID_CREDENTIALS';
  static const String tokenExpired = 'TOKEN_EXPIRED';
  static const String tokenInvalid = 'TOKEN_INVALID';
  static const String unauthorized = 'UNAUTHORIZED';
  static const String conversationNotFound = 'CONVERSATION_NOT_FOUND';
  static const String aiProviderBusy = 'AI_PROVIDER_BUSY';
  static const String aiProviderError = 'AI_PROVIDER_ERROR';
  static const String imageGenerationDisabled = 'IMAGE_GENERATION_DISABLED';

  /// An image could not be made (blocked, empty or invalid result).
  static const String imageFailedMessage =
      "Couldn't create the image. Try again or describe it differently.";

  static const String sessionEndedMessage =
      'Your session has ended. Please log in again.';
  static const String genericMessage =
      'Something went wrong. Please try again.';

  static const Map<String, String> _friendlyMessages = {
    validationError: 'Some details are not valid. Please check and try again.',
    emailTaken: 'An account with this email already exists.',
    invalidCredentials: 'Email or password is incorrect.',
    tokenExpired: sessionEndedMessage,
    tokenInvalid: sessionEndedMessage,
    unauthorized: sessionEndedMessage,
    conversationNotFound: 'This conversation no longer exists.',
    aiProviderBusy: 'AI is busy, try again in a moment',
    aiProviderError: 'The assistant could not answer. Please try again.',
    imageGenerationDisabled: "Image generation isn't available right now",
  };

  /// The app's own text for [code], or `null` when the code has none.
  static String? friendlyMessage(String? code) => _friendlyMessages[code];
}
