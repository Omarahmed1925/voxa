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

  // Stage 8 limits: every one is a 429 with Retry-After.
  static const String dailyLimitReached = 'DAILY_LIMIT_REACHED';
  static const String tooManyStreams = 'TOO_MANY_STREAMS';
  static const String imageInProgress = 'IMAGE_IN_PROGRESS';
  static const String rateLimited = 'RATE_LIMITED';
  static const String passwordIncorrect = 'PASSWORD_INCORRECT';

  // Release (spec 010).
  static const String aiConsentRequired = 'AI_CONSENT_REQUIRED';
  static const String messageNotFound = 'MESSAGE_NOT_FOUND';
  static const String imageNotFound = 'IMAGE_NOT_FOUND';

  /// The `kind` of a [dailyLimitReached] error.
  static const String limitChat = 'CHAT';
  static const String limitImage = 'IMAGE';

  /// Codes whose `retryAfterSeconds` / `Retry-After` can be long (up to a day).
  static const Set<String> limitCodes = {
    dailyLimitReached,
    tooManyStreams,
    imageInProgress,
    rateLimited,
  };

  static const String dailyLimitMessage = 'Daily limit reached.';
  static const String tooManyStreamsMessage =
      'One reply at a time. Try again in a moment.';
  static const String rateLimitedMessage =
      'Too many attempts. Try again later.';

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
    dailyLimitReached: dailyLimitMessage,
    tooManyStreams: tooManyStreamsMessage,
    imageInProgress: 'An image is still being created. Try again in a moment.',
    rateLimited: rateLimitedMessage,
    passwordIncorrect: 'The password is incorrect.',
    aiConsentRequired: 'Review how Voxa uses AI to continue.',
    messageNotFound: 'This reply no longer exists.',
    imageNotFound: 'This image no longer exists.',
  };

  /// The app's own text for [code], or `null` when the code has none.
  static String? friendlyMessage(String? code) => _friendlyMessages[code];
}
