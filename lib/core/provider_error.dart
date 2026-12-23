
enum ProviderErrorType {
  invalidConfiguration,
  authentication,
  permission,
  rateLimit,
  modelUnavailable,
  endpointUnavailable,
  network,
  timeout,
  invalidResponse,
  unsupportedCapability,
  cancelled,
  unknown,
}

class ProviderError implements Exception {
  const ProviderError({
    required this.type,
    required this.message,
    this.statusCode,
    this.retryable = false,
  });

  final ProviderErrorType type;
  final String message;
  final int? statusCode;
  final bool retryable;

  factory ProviderError.fromHttp(
    int statusCode,
    String message,
  ) {
    if (statusCode == 401) {
      return ProviderError(
        type: ProviderErrorType.authentication,
        message: 'Authentication failed. Check your API key.',
        statusCode: statusCode,
      );
    }

    if (statusCode == 403) {
      return ProviderError(
        type: ProviderErrorType.permission,
        message: 'The provider denied access to this resource.',
        statusCode: statusCode,
      );
    }

    if (statusCode == 404) {
      return ProviderError(
        type: ProviderErrorType.modelUnavailable,
        message: 'The endpoint or requested model was not found.',
        statusCode: statusCode,
      );
    }

    if (statusCode == 429) {
      return ProviderError(
        type: ProviderErrorType.rateLimit,
        message: 'The provider rate limit was reached.',
        statusCode: statusCode,
        retryable: true,
      );
    }

    if (statusCode >= 500) {
      return ProviderError(
        type: ProviderErrorType.endpointUnavailable,
        message: 'The AI provider is temporarily unavailable.',
        statusCode: statusCode,
        retryable: true,
      );
    }

    return ProviderError(
      type: ProviderErrorType.unknown,
      message: message,
      statusCode: statusCode,
    );
  }

  @override
  String toString() => message;
}
