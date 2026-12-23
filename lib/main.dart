
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:mime/mime.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const HannahApp());
}

const ink = Color(0xFF090A0C);
const panel = Color(0xFF14161A);
const panel2 = Color(0xFF1B1E23);
const line = Color(0xFF292D33);
const silver = Color(0xFFE7E9EC);
const muted = Color(0xFF9299A3);

class HannahApp extends StatelessWidget {
  const HannahApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HANNAH',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: ink,
        colorScheme: const ColorScheme.dark(
          primary: silver,
          surface: panel,
        ),
        useMaterial3: true,
        appBarTheme: const AppBarTheme(
          backgroundColor: ink,
          foregroundColor: silver,
          elevation: 0,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: panel2,
          hintStyle: const TextStyle(color: muted),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: line),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: line),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: silver),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 14,
          ),
        ),
      ),
      home: const AppShell(),
    );
  }
}

enum ApiKind {
  openai,
  anthropic,
  gemini,
  custom,
}

extension ApiKindLabel on ApiKind {
  String get label => switch (this) {
        ApiKind.openai => 'OpenAI-compatible',
        ApiKind.anthropic => 'Anthropic Messages',
        ApiKind.gemini => 'Google Gemini',
        ApiKind.custom => 'Custom OpenAI-compatible',
      };
}

class ProviderConfig {
  ProviderConfig({
    String? id,
    this.name = '',
    this.baseUrl = '',
    this.apiKey = '',
    this.model = '',
    this.kind = ApiKind.openai,
  }) : id = id ?? const Uuid().v4();

  final String id;

  String name;
  String baseUrl;
  String apiKey;
  String model;
  ApiKind kind;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'baseUrl': baseUrl,
        'apiKey': apiKey,
        'model': model,
        'kind': kind.name,
      };

  factory ProviderConfig.fromJson(Map<String, dynamic> json) {
    return ProviderConfig(
      id: json['id'] as String?,
      name: json['name'] as String? ?? '',
      baseUrl: json['baseUrl'] as String? ?? '',
      apiKey: json['apiKey'] as String? ?? '',
      model: json['model'] as String? ?? '',
      kind: ApiKind.values.firstWhere(
        (item) => item.name == json['kind'],
        orElse: () => ApiKind.openai,
      ),
    );
  }
}

class ChatMessage {
  ChatMessage({
    String? id,
    required this.role,
    required this.text,
    DateTime? createdAt,
    this.attachmentName,
  })  : id = id ?? const Uuid().v4(),
        createdAt = createdAt ?? DateTime.now();

  final String id;
  final String role;
  final String text;
  final DateTime createdAt;
  final String? attachmentName;

  Map<String, dynamic> toJson() => {
        'id': id,
        'role': role,
        'text': text,
        'createdAt': createdAt.toIso8601String(),
        'attachmentName': attachmentName,
      };

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: json['id'] as String?,
      role: json['role'] as String,
      text: json['text'] as String,
      createdAt: DateTime.tryParse(
        json['createdAt'] as String? ?? '',
      ),
      attachmentName: json['attachmentName'] as String?,
    );
  }
}

class HannahStore {
  static const secure = FlutterSecureStorage();

  static const providersKey = 'hannah.providers.v1';
  static const activeKey = 'hannah.active.v1';
  static const promptKey = 'hannah.prompt.v1';
  static const historyKey = 'hannah.history.v1';

  static Future<List<ProviderConfig>> loadProviders() async {
    final raw = await secure.read(key: providersKey);

    if (raw == null || raw.isEmpty) return [];

    try {
      return (jsonDecode(raw) as List)
          .map(
            (item) => ProviderConfig.fromJson(
              Map<String, dynamic>.from(item),
            ),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveProviders(
    List<ProviderConfig> providers,
  ) {
    return secure.write(
      key: providersKey,
      value: jsonEncode(
        providers.map((item) => item.toJson()).toList(),
      ),
    );
  }

  static Future<String?> loadActive() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(activeKey);
  }

  static Future<void> saveActive(String id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(activeKey, id);
  }

  static Future<String> loadPrompt() async {
    final prefs = await SharedPreferences.getInstance();

    return prefs.getString(promptKey) ??
        'You are HANNAH, a thoughtful and capable AI assistant. '
        'Be accurate, useful and transparent about uncertainty and limitations.';
  }

  static Future<void> savePrompt(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(promptKey, value);
  }

  static Future<List<ChatMessage>> loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(historyKey);

    if (raw == null) return [];

    try {
      return (jsonDecode(raw) as List)
          .map(
            (item) => ChatMessage.fromJson(
              Map<String, dynamic>.from(item),
            ),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveHistory(
    List<ChatMessage> messages,
  ) async {
    final clipped = messages.length > 120
        ? messages.sublist(messages.length - 120)
        : messages;

    final prefs = await SharedPreferences.getInstance();

    await prefs.setString(
      historyKey,
      jsonEncode(
        clipped.map((item) => item.toJson()).toList(),
      ),
    );
  }
}

class ProviderClient {
  static Uri endpoint(ProviderConfig provider) {
    var base = provider.baseUrl.trim();

    if (base.isEmpty) {
      throw Exception('Enter an API endpoint.');
    }

    if (!base.startsWith('https://') &&
        !base.startsWith('http://')) {
      base = 'https://$base';
    }

    base = base.replaceFirst(RegExp(r'/+$'), '');

    return switch (provider.kind) {
      ApiKind.openai || ApiKind.custom => Uri.parse(
          base.endsWith('/chat/completions')
              ? base
              : '$base/chat/completions',
        ),
      ApiKind.anthropic => Uri.parse(
          base.endsWith('/messages')
              ? base
              : '$base/v1/messages',
        ),
      ApiKind.gemini => Uri.parse(
          base.contains(':generateContent')
              ? base
              : '$base/v1beta/models/${provider.model}:generateContent',
        ),
    };
  }

  static Future<String> test(
    ProviderConfig provider,
  ) async {
    return send(
      provider,
      [
        ChatMessage(
          role: 'user',
          text: 'Reply with exactly: HANNAH connection test successful.',
        ),
      ],
      'You are performing an API connectivity test. Reply briefly.',
    );
  }

  static Future<String> send(
    ProviderConfig provider,
    List<ChatMessage> history,
    String systemPrompt, {
    PlatformFile? attachment,
  }) async {
    if (provider.apiKey.trim().isEmpty) {
      throw Exception('API key is missing.');
    }

    if (provider.model.trim().isEmpty) {
      throw Exception('Model ID is missing.');
    }

    final uri = endpoint(provider);

    final recent = history.length > 24
        ? history.sublist(history.length - 24)
        : history;

    final headers = <String, String>{
      'Content-Type': 'application/json',
    };

    Map<String, dynamic> body;

    if (provider.kind == ApiKind.anthropic) {
      headers.addAll({
        'x-api-key': provider.apiKey,
        'anthropic-version': '2023-06-01',
      });

      final contents = recent
          .where((item) => item.role != 'system')
          .map(
            (item) => {
              'role': item.role == 'assistant'
                  ? 'assistant'
                  : 'user',
              'content': item.text,
            },
          )
          .toList();

      if (attachment != null) {
        throw Exception(
          'Attachments are not yet implemented for this adapter.',
        );
      }

      body = {
        'model': provider.model,
        'max_tokens': 2048,
        'system': systemPrompt,
        'messages': contents,
      };
    } else if (provider.kind == ApiKind.gemini) {
      final geminiUri = uri.replace(
        queryParameters: {
          'key': provider.apiKey,
        },
      );

      final contents = recent
          .where((item) => item.role != 'system')
          .map(
            (item) => {
              'role': item.role == 'assistant'
                  ? 'model'
                  : 'user',
              'parts': [
                {'text': item.text},
              ],
            },
          )
          .toList();

      if (attachment != null) {
        throw Exception(
          'Gemini attachments require a provider-specific media adapter.',
        );
      }

      body = {
        'systemInstruction': {
          'parts': [
            {'text': systemPrompt},
          ],
        },
        'contents': contents,
        'generationConfig': {
          'maxOutputTokens': 2048,
        },
      };

      final response = await http
          .post(
            geminiUri,
            headers: headers,
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 90));

      return _parseGemini(response);
    } else {
      headers['Authorization'] = 'Bearer ${provider.apiKey}';

      final contents = <Map<String, dynamic>>[
        {
          'role': 'system',
          'content': systemPrompt,
        },
        ...recent.map(
          (item) => {
            'role': item.role,
            'content': item.text,
          },
        ),
      ];

      if (attachment != null) {
        final mime = lookupMimeType(attachment.name) ??
            'application/octet-stream';

        if (!mime.startsWith('image/')) {
          throw Exception(
            'This adapter currently sends image attachments only. '
            'Video, audio and documents need provider-specific support.',
          );
        }

        final bytes = attachment.bytes ??
            (attachment.path == null
                ? null
                : await File(attachment.path!).readAsBytes());

        if (bytes == null) {
          throw Exception('Could not read the selected image.');
        }

        final imageData =
            'data:$mime;base64,${base64Encode(bytes)}';

        final last = contents.last;

        last['content'] = [
          {
            'type': 'text',
            'text': last['content'] as String,
          },
          {
            'type': 'image_url',
            'image_url': {
              'url': imageData,
            },
          },
        ];
      }

      body = {
        'model': provider.model,
        'messages': contents,
        'max_tokens': 2048,
      };
    }

    final response = await http
        .post(
          uri,
          headers: headers,
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 90));

    if (response.statusCode < 200 ||
        response.statusCode >= 300) {
      throw Exception(
        'HTTP ${response.statusCode}: ${_errorMessage(response.body)}',
      );
    }

    final data = jsonDecode(response.body)
        as Map<String, dynamic>;

    if (provider.kind == ApiKind.anthropic) {
      final blocks = data['content'] as List? ?? [];

      final text = blocks
          .whereType<Map>()
          .where((block) => block['type'] == 'text')
          .map((block) => block['text'] ?? '')
          .join('\n');

      if (text.isEmpty) {
        throw Exception('The provider returned no text content.');
      }

      return text;
    }

    final choices = data['choices'] as List? ?? [];

    if (choices.isEmpty) {
      throw Exception(
        'The API responded but returned no choices.',
      );
    }

    final message =
        (choices.first as Map)['message'] as Map?;

    final content = message?['content'];

    if (content is String && content.isNotEmpty) {
      return content;
    }

    if (content is List) {
      return content
          .map(
            (part) => part is Map ? part['text'] ?? '' : '',
          )
          .join('\n');
    }

    throw Exception('Unrecognized or empty response format.');
  }

  static String _parseGemini(http.Response response) {
    if (response.statusCode < 200 ||
        response.statusCode >= 300) {
      throw Exception(
        'HTTP ${response.statusCode}: ${_errorMessage(response.body)}',
      );
    }

    final data = jsonDecode(response.body)
        as Map<String, dynamic>;

    final candidates = data['candidates'] as List? ?? [];

    if (candidates.isEmpty) {
      throw Exception('Gemini returned no candidates.');
    }

    final parts =
        ((candidates.first as Map)['content'] as Map?)?['parts']
            as List? ??
        [];

    final text = parts
        .map(
          (part) => part is Map ? part['text'] ?? '' : '',
        )
        .join('\n');

    if (text.isEmpty) {
      throw Exception('Gemini returned an empty response.');
    }

    return text;
  }

  static String _errorMessage(String raw) {
    try {
      final decoded = jsonDecode(raw);

      if (decoded is Map) {
        final error = decoded['error'];

        if (error is Map && error['message'] != null) {
          return error['message'].toString();
        }

        return (decoded['message'] ?? error ?? raw).toString();
      }
    } catch (_) {}

    return raw.length > 450
        ? raw.substring(0, 450)
        : raw;
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int tab = 0;

  List<ProviderConfig> providers = [];
  String? activeId;
  String prompt = '';

  List<ChatMessage> messages = [];

  bool busy = false;

  PlatformFile? attachment;

  final input = TextEditingController();

  ProviderConfig? get active {
    for (final item in providers) {
      if (item.id == activeId) return item;
    }

    return providers.isEmpty ? null : providers.first;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final loaded = await Future.wait([
      HannahStore.loadProviders(),
      HannahStore.loadHistory(),
      HannahStore.loadPrompt(),
      HannahStore.loadActive(),
    ]);

    if (!mounted) return;

    setState(() {
      providers = loaded[0] as List<ProviderConfig>;
      messages = loaded[1] as List<ChatMessage>;
      prompt = loaded[2] as String;
      activeId = loaded[3] as String?;
    });
  }

  Future<void> _save() async {
    await HannahStore.saveProviders(providers);
    await HannahStore.saveHistory(messages);
  }

  Future<void> _send() async {
    final text = input.text.trim();

    if ((text.isEmpty && attachment == null) || busy) {
      return;
    }

    final provider = active;

    if (provider == null) {
      setState(() => tab = 1);
      _snack('Add an AI connection before starting a chat.');
      return;
    }

    final picked = attachment;

    final userMessage = ChatMessage(
      role: 'user',
      text: text.isEmpty
          ? 'Please analyze the attached image.'
          : text,
      attachmentName: picked?.name,
    );

    setState(() {
      messages.add(userMessage);
      input.clear();
      attachment = null;
      busy = true;
    });

    await HannahStore.saveHistory(messages);

    try {
      final answer = await ProviderClient.send(
        provider,
        messages,
        prompt,
        attachment: picked,
      );

      if (mounted) {
        setState(() {
          messages.add(
            ChatMessage(
              role: 'assistant',
              text: answer,
            ),
          );
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          messages.add(
            ChatMessage(
              role: 'assistant',
              text: 'Request failed\n\n'
                  '${error.toString().replaceFirst('Exception: ', '')}',
            ),
          );
        });
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        await HannahStore.saveHistory(messages);
      }
    }
  }

  Future<void> _pick() async {
    final result = await FilePicker.platform.pickFiles(
      withData: true,
      type: FileType.any,
    );

    if (result != null && result.files.isNotEmpty) {
      setState(() => attachment = result.files.first);
    }
  }

  Future<void> _addProvider() async {
    final result = await showDialog<ProviderConfig>(
      context: context,
      builder: (_) => const ProviderDialog(),
    );

    if (result == null) return;

    setState(() {
      providers.add(result);
      activeId = result.id;
    });

    await HannahStore.saveActive(result.id);
    await _save();
  }

  Future<void> _editProvider(
    ProviderConfig provider,
  ) async {
    final result = await showDialog<ProviderConfig>(
      context: context,
      builder: (_) => ProviderDialog(existing: provider),
    );

    if (result == null) return;

    setState(() {
      final index = providers.indexWhere(
        (item) => item.id == provider.id,
      );

      if (index >= 0) {
        providers[index] = result;
      }
    });

    await _save();
  }

  Future<void> _deleteProvider(
    ProviderConfig provider,
  ) async {
    setState(() {
      providers.removeWhere(
        (item) => item.id == provider.id,
      );

      if (activeId == provider.id) {
        activeId = providers.isEmpty
            ? null
            : providers.first.id;
      }
    });

    if (activeId != null) {
      await HannahStore.saveActive(activeId!);
    }

    await _save();
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                border: Border.all(color: muted),
                borderRadius: BorderRadius.circular(9),
              ),
              child: const Center(
                child: Text(
                  'H',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              'HANNAH',
              style: TextStyle(
                letterSpacing: 2.2,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
          ],
        ),
        actions: [
          if (tab == 0)
            IconButton(
              tooltip: 'New chat',
              onPressed: () async {
                setState(() => messages = []);
                await HannahStore.saveHistory(messages);
              },
              icon: const Icon(Icons.add_comment_outlined),
            ),
          IconButton(
            tooltip: 'Settings',
            onPressed: () => setState(() => tab = 1),
            icon: const Icon(Icons.tune),
          ),
        ],
      ),
      body: SafeArea(
        child: IndexedStack(
          index: tab,
          children: [
            _chat(),
            SettingsView(
              providers: providers,
              activeId: activeId,
              prompt: prompt,
              onAdd: _addProvider,
              onEdit: _editProvider,
              onDelete: _deleteProvider,
              onSelect: (id) async {
                setState(() => activeId = id);
                await HannahStore.saveActive(id);
              },
              onPromptSave: (value) async {
                setState(() => prompt = value);
                await HannahStore.savePrompt(value);
              },
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: panel,
        selectedIndex: tab,
        onDestinationSelected: (value) {
          setState(() => tab = value);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            selectedIcon: Icon(Icons.chat_bubble),
            label: 'Chat',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }

  Widget _chat() {
    return Column(
      children: [
        if (active != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 9,
            ),
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: line),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.circle,
                  size: 8,
                  color: Color(0xFF86B89A),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    '${active!.name.isEmpty ? active!.kind.label : active!.name}  ·  ${active!.model}',
                    style: const TextStyle(
                      color: muted,
                      fontSize: 12,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => tab = 1),
                  child: const Text('Change'),
                ),
              ],
            ),
          ),
        Expanded(
          child: messages.isEmpty
              ? _empty()
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(
                    15,
                    18,
                    15,
                    12,
                  ),
                  itemCount: messages.length + (busy ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == messages.length) {
                      return const Padding(
                        padding: EdgeInsets.all(12),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
                            ),
                            SizedBox(width: 10),
                            Text(
                              'HANNAH is thinking…',
                              style: TextStyle(
                                color: muted,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    final message = messages[index];
                    final isUser = message.role == 'user';

                    return Align(
                      alignment: isUser
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        constraints: const BoxConstraints(
                          maxWidth: 760,
                        ),
                        margin: const EdgeInsets.only(bottom: 13),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isUser ? panel2 : panel,
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(color: line),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isUser ? 'YOU' : 'HANNAH',
                              style: const TextStyle(
                                color: muted,
                                fontSize: 10,
                                letterSpacing: 1.2,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (message.attachmentName != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 7),
                                child: Text(
                                  'Attachment: ${message.attachmentName}',
                                  style: const TextStyle(
                                    color: silver,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            const SizedBox(height: 6),
                            if (isUser)
                              SelectableText(message.text)
                            else
                              MarkdownBody(
                                data: message.text,
                                selectable: true,
                                styleSheet:
                                    MarkdownStyleSheet.fromTheme(
                                  Theme.of(context),
                                ).copyWith(
                                  p: const TextStyle(
                                    height: 1.5,
                                    color: silver,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        if (attachment != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
            child: Row(
              children: [
                const Icon(
                  Icons.attach_file,
                  size: 16,
                  color: muted,
                ),
                Expanded(
                  child: Text(
                    attachment!.name,
                    style: const TextStyle(
                      color: muted,
                      fontSize: 12,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  onPressed: () {
                    setState(() => attachment = null);
                  },
                  icon: const Icon(Icons.close, size: 18),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 7, 10, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IconButton(
                onPressed: busy ? null : _pick,
                tooltip: 'Attach file',
                icon: const Icon(Icons.add_circle_outline),
              ),
              Expanded(
                child: TextField(
                  controller: input,
                  minLines: 1,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    hintText: 'Message HANNAH…',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: busy ? null : _send,
                style: IconButton.styleFrom(
                  backgroundColor: silver,
                  foregroundColor: ink,
                ),
                icon: busy
                    ? const SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.arrow_upward),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _empty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                border: Border.all(color: muted),
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Center(
                child: Text(
                  'H',
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w300,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 22),
            const Text(
              'A clearer way to work with AI.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w500,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 9),
            const Text(
              'Connect a model you trust, set its instructions, '
              'and start a conversation.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: muted,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: () => setState(() => tab = 1),
              icon: const Icon(Icons.link),
              label: const Text('Configure an AI connection'),
            ),
          ],
        ),
      ),
    );
  }
}

class SettingsView extends StatelessWidget {
  const SettingsView({
    super.key,
    required this.providers,
    required this.activeId,
    required this.prompt,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    required this.onSelect,
    required this.onPromptSave,
  });

  final List<ProviderConfig> providers;
  final String? activeId;
  final String prompt;

  final VoidCallback onAdd;
  final ValueChanged<ProviderConfig> onEdit;
  final ValueChanged<ProviderConfig> onDelete;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onPromptSave;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 30),
      children: [
        const Text(
          'CONFIGURATION',
          style: TextStyle(
            color: muted,
            fontSize: 11,
            letterSpacing: 1.6,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Your connections',
          style: TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.7,
          ),
        ),
        const SizedBox(height: 5),
        const Text(
          'Bring your own API credentials. '
          'Keys are stored securely on this device.',
          style: TextStyle(
            color: muted,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 18),
        ...providers.map(
          (provider) => Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: panel,
              border: Border.all(
                color: provider.id == activeId ? silver : line,
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Radio<String>(
                  value: provider.id,
                  groupValue: activeId,
                  onChanged: (value) {
                    if (value != null) onSelect(value);
                  },
                  activeColor: silver,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        provider.name.isEmpty
                            ? provider.kind.label
                            : provider.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${provider.kind.label} · ${provider.model}',
                        style: const TextStyle(
                          color: muted,
                          fontSize: 12,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => onEdit(provider),
                  icon: const Icon(
                    Icons.edit_outlined,
                    size: 19,
                  ),
                ),
                IconButton(
                  onPressed: () => _confirmDelete(
                    context,
                    provider,
                  ),
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 19,
                    color: muted,
                  ),
                ),
              ],
            ),
          ),
        ),
        OutlinedButton.icon(
          onPressed: onAdd,
          icon: const Icon(Icons.add),
          label: const Text('Add API connection'),
        ),
        const SizedBox(height: 28),
        const Divider(color: line),
        const SizedBox(height: 18),
        const Text(
          'SYSTEM PROMPT',
          style: TextStyle(
            color: muted,
            fontSize: 11,
            letterSpacing: 1.6,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Shape the assistant',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Sent with requests to providers that support '
          'system instructions.',
          style: TextStyle(
            color: muted,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 12),
        PromptEditor(
          initial: prompt,
          onSave: onPromptSave,
        ),
        const SizedBox(height: 26),
        const Divider(color: line),
        const SizedBox(height: 14),
        const Text(
          'PRIVACY',
          style: TextStyle(
            color: muted,
            fontSize: 11,
            letterSpacing: 1.6,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'API keys are held in platform secure storage. '
          'Chat history stays on this device. Messages and '
          'attachments are sent to the selected AI provider '
          'when you submit them.',
          style: TextStyle(
            color: muted,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 20),
        const Center(
          child: Text(
            'HANNAH  ·  0.1.0  ·  Anonymous-beta',
            style: TextStyle(
              color: muted,
              fontSize: 11,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    ProviderConfig provider,
  ) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: panel,
        title: const Text('Remove connection?'),
        content: Text(
          'Remove ${provider.name.isEmpty ? provider.kind.label : provider.name} from this device?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (yes == true) onDelete(provider);
  }
}

class PromptEditor extends StatefulWidget {
  const PromptEditor({
    super.key,
    required this.initial,
    required this.onSave,
  });

  final String initial;
  final ValueChanged<String> onSave;

  @override
  State<PromptEditor> createState() => _PromptEditorState();
}

class _PromptEditorState extends State<PromptEditor> {
  late final controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextField(
          controller: controller,
          minLines: 6,
          maxLines: 12,
          decoration: const InputDecoration(
            hintText: 'Write the system prompt…',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 9),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            onPressed: () {
              widget.onSave(controller.text.trim());

              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'System prompt saved on this device.',
                  ),
                ),
              );
            },
            child: const Text('Save instructions'),
          ),
        ),
      ],
    );
  }
}

class ProviderDialog extends StatefulWidget {
  const ProviderDialog({
    super.key,
    this.existing,
  });

  final ProviderConfig? existing;

  @override
  State<ProviderDialog> createState() => _ProviderDialogState();
}

class _ProviderDialogState extends State<ProviderDialog> {
  late final name = TextEditingController(
    text: widget.existing?.name ?? '',
  );

  late final endpointController = TextEditingController(
    text: widget.existing?.baseUrl ?? '',
  );

  late final key = TextEditingController(
    text: widget.existing?.apiKey ?? '',
  );

  late final model = TextEditingController(
    text: widget.existing?.model ?? '',
  );

  late ApiKind kind =
      widget.existing?.kind ?? ApiKind.openai;

  bool obscure = true;
  bool testing = false;

  String? status;

  @override
  void dispose() {
    name.dispose();
    endpointController.dispose();
    key.dispose();
    model.dispose();
    super.dispose();
  }

  ProviderConfig config() {
    return ProviderConfig(
      id: widget.existing?.id,
      name: name.text.trim(),
      baseUrl: endpointController.text.trim(),
      apiKey: key.text.trim(),
      model: model.text.trim(),
      kind: kind,
    );
  }

  Future<void> testConnection() async {
    final current = config();

    if (current.baseUrl.isEmpty ||
        current.apiKey.isEmpty ||
        current.model.isEmpty) {
      setState(() {
        status =
            'Endpoint, API key and model ID are required.';
      });
      return;
    }

    setState(() {
      testing = true;
      status =
          'Checking endpoint, authentication and model response…';
    });

    try {
      await ProviderClient.test(current);

      if (mounted) {
        setState(() {
          status =
              'Connection successful. The model returned a response.';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          status =
              'Connection failed: ${error.toString().replaceFirst('Exception: ', '')}';
        });
      }
    } finally {
      if (mounted) {
        setState(() => testing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: panel,
      title: Text(
        widget.existing == null
            ? 'Add connection'
            : 'Edit connection',
      ),
      content: SizedBox(
        width: 470,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(
                  labelText: 'Connection name',
                  hintText: 'My preferred model',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<ApiKind>(
                value: kind,
                decoration: const InputDecoration(
                  labelText: 'API format',
                ),
                items: ApiKind.values.map(
                  (value) {
                    return DropdownMenuItem(
                      value: value,
                      child: Text(value.label),
                    );
                  },
                ).toList(),
                onChanged: (value) {
                  if (value != null) {
                    setState(() => kind = value);
                  }
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: endpointController,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'API base URL',
                  hintText: 'https://api.example.com/v1',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: key,
                obscureText: obscure,
                decoration: InputDecoration(
                  labelText: 'API key',
                  suffixIcon: IconButton(
                    onPressed: () {
                      setState(() => obscure = !obscure);
                    },
                    icon: Icon(
                      obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: model,
                decoration: const InputDecoration(
                  labelText: 'Model ID',
                  hintText: 'model-name',
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: testing ? null : testConnection,
                  icon: testing
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.wifi_tethering),
                  label: Text(
                    testing ? 'Testing…' : 'Test connection',
                  ),
                ),
              ),
              if (status != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    status!,
                    style: TextStyle(
                      color: status!.startsWith(
                        'Connection successful',
                      )
                          ? const Color(0xFF91C5A8)
                          : muted,
                      fontSize: 12,
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              const Text(
                'Keys are stored in secure device storage. '
                'Never commit API keys to GitHub.',
                style: TextStyle(
                  color: muted,
                  fontSize: 11,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final value = config();

            if (value.baseUrl.isEmpty ||
                value.apiKey.isEmpty ||
                value.model.isEmpty) {
              setState(() {
                status =
                    'Endpoint, API key and model ID are required.';
              });
              return;
            }

            Navigator.pop(context, value);
          },
          child: const Text('Save connection'),
        ),
      ],
    );
  }
}
