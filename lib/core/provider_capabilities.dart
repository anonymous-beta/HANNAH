enum MediaCapability {
  text,
  image,
  audioInput,
  audioOutput,
  video,
  documents,
}

class ProviderCapabilities {
  const ProviderCapabilities({
    this.media = const {MediaCapability.text},
    this.streaming = false,
    this.toolCalling = false,
    this.systemInstructions = true,
    this.jsonMode = false,
  });

  final Set<MediaCapability> media;
  final bool streaming;
  final bool toolCalling;
  final bool systemInstructions;
  final bool jsonMode;

  bool supports(MediaCapability capability) {
    return media.contains(capability);
  }

  Map<String, dynamic> toJson() {
    return {
      'media': media.map((item) => item.name).toList(),
      'streaming': streaming,
      'toolCalling': toolCalling,
      'systemInstructions': systemInstructions,
      'jsonMode': jsonMode,
    };
  }

  factory ProviderCapabilities.fromJson(
    Map<String, dynamic> json,
  ) {
    final supported = <MediaCapability>{};

    for (final value in json['media'] as List? ?? []) {
      for (final capability in MediaCapability.values) {
        if (capability.name == value) {
          supported.add(capability);
        }
      }
    }

    return ProviderCapabilities(
      media: supported.isEmpty
          ? const {MediaCapability.text}
          : supported,
      streaming: json['streaming'] == true,
      toolCalling: json['toolCalling'] == true,
      systemInstructions:
          json['systemInstructions'] != false,
      jsonMode: json['jsonMode'] == true,
    );
  }
}
