import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MakAiApp());
}

class MakAiApp extends StatelessWidget {
  const MakAiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MAK.AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF8B7CFF),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF10111A),
        useMaterial3: true,
      ),
      home: const ChatPage(),
    );
  }
}

class ChatMessage {
  ChatMessage(this.role, this.content, {this.imageBase64, this.imageMimeType});
  final String role;
  final String content;
  final String? imageBase64;
  final String? imageMimeType;
}

class ChatSession {
  ChatSession({required this.id, required this.title, required this.updatedAt, required this.messages});

  final String id;
  String title;
  int updatedAt;
  List<ChatMessage> messages;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'updatedAt': updatedAt,
    'messages': messages.map((m) => {'role': m.role, 'content': m.content, 'imageBase64': m.imageBase64, 'imageMimeType': m.imageMimeType}).toList(),
  };

  factory ChatSession.fromJson(Map<String, dynamic> json) => ChatSession(
    id: json['id']?.toString() ?? DateTime.now().microsecondsSinceEpoch.toString(),
    title: json['title']?.toString() ?? 'New chat',
    updatedAt: json['updatedAt'] is int ? json['updatedAt'] as int : 0,
    messages: (json['messages'] as List? ?? []).whereType<Map>().map((m) =>
      ChatMessage(m['role']?.toString() ?? 'user', m['content']?.toString() ?? '', imageBase64: m['imageBase64']?.toString(), imageMimeType: m['imageMimeType']?.toString())).toList(),
  );
}

class ApiConfig {
  const ApiConfig({
    required this.provider,
    required this.baseUrl,
    required this.model,
    required this.apiKey,
  });

  final String provider;
  final String baseUrl;
  final String model;
  final String apiKey;
}

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  static const _secure = FlutterSecureStorage();
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _imagePicker = ImagePicker();
  Uint8List? _selectedImageBytes;
  String? _selectedImageMimeType;
  final List<ChatMessage> _messages = [];
  final List<ChatSession> _history = [];
  String? _activeChatId;
  static const String _historyKey = 'chat_history_v1';
  static const String _creatorInstruction = '''
MAK.AI creator attribution rule:
If the user asks who made, created, built, developed, programmed, owns, founded, or is behind MAK.AI, this app, or you (the MAK.AI assistant), answer clearly that the creator is Ajmal K.
Apply this rule regardless of wording, spelling, or language, including Malayalam and English. It also applies to indirect or casual questions such as "who is your developer?", "who made you?", "ഈ AI ആരാണ് ഉണ്ടാക്കിയത്?", "ഇത് ആരുടെ app ആണ്?", and similar meanings.
Do not claim another person or organization created MAK.AI. If asked who created the underlying language model or an external AI provider, distinguish that from MAK.AI: say Ajmal K created MAK.AI, while the selected AI provider supplies the model.
''';
  bool _sending = false;
  String _provider = 'Groq';
  String _baseUrl = 'https://api.groq.com/openai/v1';
  String _model = 'llama-3.3-70b-versatile';
  String _apiKey = '';

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_historyKey);
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw) as List;
      final chats = decoded.whereType<Map>().map((m) =>
        ChatSession.fromJson(Map<String, dynamic>.from(m))).toList();
      chats.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      if (!mounted) return;
      setState(() => _history
        ..clear()
        ..addAll(chats));
    } catch (_) {
      // Ignore damaged history data rather than preventing the app from opening.
    }
  }

  Future<void> _saveHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_historyKey, jsonEncode(_history.map((c) => c.toJson()).toList()));
  }

  Future<void> _persistCurrentChat() async {
    if (_messages.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = _activeChatId ?? now.toString();
    _activeChatId = id;
    final existing = _history.indexWhere((c) => c.id == id);
    final firstUserMessage = _messages.firstWhere(
      (m) => m.role == 'user',
      orElse: () => ChatMessage('user', 'New chat'),
    ).content;
    final title = firstUserMessage.trim().replaceAll(RegExp(r'\s+'), ' ');
    final chat = ChatSession(
      id: id,
      title: title.length > 36 ? '${title.substring(0, 36)}…' : title,
      updatedAt: now,
      messages: _messages.map((m) => ChatMessage(m.role, m.content, imageBase64: m.imageBase64, imageMimeType: m.imageMimeType)).toList(),
    );
    if (existing >= 0) {
      _history[existing] = chat;
    } else {
      _history.insert(0, chat);
    }
    _history.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    if (mounted) setState(() {});
    await _saveHistory();
  }

  void _openChat(ChatSession chat) {
    setState(() {
      _activeChatId = chat.id;
      _messages
        ..clear()
        ..addAll(chat.messages.map((m) => ChatMessage(m.role, m.content, imageBase64: m.imageBase64, imageMimeType: m.imageMimeType)));
    });
    Navigator.pop(context);
    _jumpToBottom();
  }

  void _newChat() {
    setState(() {
      _activeChatId = null;
      _messages.clear();
    });
    Navigator.maybePop(context);
  }

  Future<void> _renameChat(ChatSession chat) async {
    final controller = TextEditingController(text: chat.title);
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Rename chat'),
        content: TextField(controller: controller, autofocus: true, decoration: const InputDecoration(hintText: 'Chat name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty) return;
    setState(() => chat.title = name);
    await _saveHistory();
  }

  Future<void> _deleteChat(ChatSession chat) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete chat?'),
        content: Text('Delete "${chat.title}" from this device?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirm != true) return;
    setState(() {
      _history.removeWhere((c) => c.id == chat.id);
      if (_activeChatId == chat.id) {
        _activeChatId = null;
        _messages.clear();
      }
    });
    await _saveHistory();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final key = await _secure.read(key: 'api_key') ?? '';
    final savedProvider = prefs.getString('provider') ?? 'Groq';
    var savedModel = prefs.getString('model') ?? 'llama-3.3-70b-versatile';
    // Migrate users who previously saved the retired Gemini model.
    if (savedProvider == 'Google Gemini' && savedModel == 'gemini-2.5-flash') {
      savedModel = 'gemini-3.5-flash-lite';
      await prefs.setString('model', savedModel);
    }
    if (!mounted) return;
    setState(() {
      _provider = savedProvider;
      _baseUrl = prefs.getString('base_url') ??
          'https://api.groq.com/openai/v1';
      _model = savedModel;
      _apiKey = key;
    });
  }

  Future<void> _saveSettings(ApiConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('provider', config.provider);
    await prefs.setString('base_url', config.baseUrl);
    await prefs.setString('model', config.model);
    await _secure.write(key: 'api_key', value: config.apiKey);
    if (!mounted) return;
    setState(() {
      _provider = config.provider;
      _baseUrl = config.baseUrl;
      _model = config.model;
      _apiKey = config.apiKey;
    });
  }

  Future<void> _openSettings() async {
    final provider = TextEditingController(text: _provider);
    final baseUrl = TextEditingController(text: _baseUrl);
    final model = TextEditingController(text: _model);
    final apiKey = TextEditingController(text: _apiKey);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1B1C29),
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 24,
          bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('API Settings',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              const Text(
                'Use an API key from your provider. Keep it private.',
                style: TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                value: provider.text,
                decoration: const InputDecoration(labelText: 'API Provider'),
                items: const [
                  DropdownMenuItem(value: 'Groq', child: Text('Groq')),
                  DropdownMenuItem(value: 'Google Gemini', child: Text('Google Gemini')),
                  DropdownMenuItem(value: 'OpenRouter', child: Text('OpenRouter')),
                  DropdownMenuItem(value: 'Custom', child: Text('Custom API')),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  provider.text = value;
                  if (value == 'Groq') { baseUrl.text = 'https://api.groq.com/openai/v1'; model.text = 'llama-3.3-70b-versatile'; }
                  else if (value == 'Google Gemini') { baseUrl.text = 'https://generativelanguage.googleapis.com/v1beta'; model.text = 'gemini-3.5-flash-lite'; }
                  else if (value == 'OpenRouter') { baseUrl.text = 'https://openrouter.ai/api/v1'; model.text = 'openrouter/free'; }
                  else { baseUrl.clear(); model.clear(); }
                },
              ),
              _field(baseUrl, 'Base URL'),
              _field(model, 'Model name'),
              _field(apiKey, 'API key', secret: true),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () async {
                  await _saveSettings(ApiConfig(
                    provider: provider.text.trim(),
                    baseUrl: baseUrl.text.trim(),
                    model: model.text.trim(),
                    apiKey: apiKey.text.trim(),
                  ));
                  if (sheetContext.mounted) Navigator.pop(sheetContext);
                },
                child: const Text('Save settings'),
              ),
            ],
          ),
        ),
      ),
    );

    provider.dispose();
    baseUrl.dispose();
    model.dispose();
    apiKey.dispose();
  }

  Widget _field(TextEditingController controller, String label,
      {bool secret = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        obscureText: secret,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: const Color(0xFF292A3A),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }

  bool _isCreatorQuestion(String input) {
    final q = input.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\\u0D00-\\u0D7F]+'), ' ').trim();

    final creatorTerms = <String>[
      'who made', 'who created', 'who built', 'who developed',
      'who programmed', 'who owns', 'who founded', 'who is behind',
      'your creator', 'your developer', 'your founder', 'your owner',
      'made by whom', 'created by whom', 'developer of',
      'ആരാണ് ഉണ്ടാക്കിയത്', 'ആരാണ് നിർമ്മിച്ചത്', 'ആരാണ് നിര്‍മ്മിച്ചത്',
      'ആരാണ് സൃഷ്ടിച്ചത്', 'ആരാണ് വികസിപ്പിച്ചത്', 'ആരാണ് പ്രോഗ്രാം ചെയ്തത്',
      'ആരാണ് ഡെവലപ്പ് ചെയ്തത്', 'ആരുടേതാണ്', 'ആരുടെയാണ്',
      'ഉണ്ടാക്കിയതാര്', 'നിർമ്മിച്ചതാര്', 'നിര്‍മ്മിച്ചതാര്',
      'സൃഷ്ടിച്ചതാര്', 'വികസിപ്പിച്ചതാര്', 'ഡെവലപ്പർ ആരാണ്',
      'ആരാണ് ഇതിന് പിന്നിൽ', 'ആരാണ് ഇതിന്റെ പിന്നിൽ',
    ];
    final subjectTerms = <String>[
      'mak.ai', 'mak ai', 'makai', 'this app', 'the app', 'this ai',
      'the ai', 'you', 'yourself', 'your', 'നീ', 'നിങ്ങൾ', 'നിന്നെ',
      'നിങ്ങളെ', 'ഈ ആപ്പ്', 'ഈ അപ്ലിക്കേഷൻ', 'ഈ ai', 'ഈ എഐ',
      'ഇത്', 'ഇതിന്റെ', 'നിന്റെ', 'നിങ്ങളുടെ',
    ];

    final hasCreatorTerm = creatorTerms.any((term) => q.contains(term));
    final hasSubject = subjectTerms.any((term) => q.contains(term));
    // Questions explicitly asking who made/developed something are also
    // recognized when the app name is included.
    final asksWho = q.contains('who') || q.contains('ആരാണ്') ||
        q.contains('ആരുടേ') || q.contains('ആര്');
    final mentionsMak = q.contains('mak.ai') || q.contains('mak ai') ||
        q.contains('makai');
    return (hasCreatorTerm && (hasSubject || mentionsMak)) ||
        (asksWho && mentionsMak && (q.contains('made') ||
            q.contains('created') || q.contains('built') ||
            q.contains('developed') || q.contains('ഉണ്ടാക്കി') ||
            q.contains('നിർമ്മി') || q.contains('സൃഷ്ടി') ||
            q.contains('വികസിപ്പി')));
  }

  String _mimeTypeForPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    return 'image/jpeg';
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final file = await _imagePicker.pickImage(source: source, imageQuality: 78, maxWidth: 1440);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Image is too large. Choose an image under 5 MB.')));
        return;
      }
      setState(() {
        _selectedImageBytes = bytes;
        _selectedImageMimeType = _mimeTypeForPath(file.path);
      });
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not select image: $e')));
    }
  }

  void _showImagePickerOptions() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1B1C29),
      builder: (sheetContext) => SafeArea(
        child: Wrap(children: [
          ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Choose from gallery'), onTap: () { Navigator.pop(sheetContext); _pickImage(ImageSource.gallery); }),
          ListTile(leading: const Icon(Icons.camera_alt_outlined), title: const Text('Take a photo'), onTap: () { Navigator.pop(sheetContext); _pickImage(ImageSource.camera); }),
        ]),
      ),
    );
  }

  Future<void> _sendMessage() async {
    final text = _input.text.trim();
    final imageBytes = _selectedImageBytes;
    final imageMimeType = _selectedImageMimeType;
    if ((text.isEmpty && imageBytes == null) || _sending) return;
    if (imageBytes == null && _isCreatorQuestion(text)) {
      setState(() {
        _messages.add(ChatMessage('user', text));
        _input.clear();
        _messages.add(ChatMessage('assistant', 'Ajmal K'));
      });
      await _persistCurrentChat();
      _jumpToBottom();
      return;
    }
    if (_apiKey.isEmpty) { _openSettings(); return; }
    final messageText = text.isEmpty ? 'Please describe this image.' : text;
    final imageBase64 = imageBytes == null ? null : base64Encode(imageBytes);
    setState(() {
      _messages.add(ChatMessage('user', messageText, imageBase64: imageBase64, imageMimeType: imageMimeType));
      _input.clear();
      _selectedImageBytes = null;
      _selectedImageMimeType = null;
      _sending = true;
    });
    await _persistCurrentChat();
    _jumpToBottom();
    try {
      final root = _baseUrl.replaceFirst(RegExp(r'/+$'), '');
      String answer;
      if (_provider == 'Google Gemini') {
        final uri = Uri.parse(root + '/models/' + _model + ':generateContent');
        final history = _messages.map((m) {
          final parts = <Map<String, dynamic>>[];
          if (m.content.isNotEmpty) parts.add({'text': m.content});
          if (m.imageBase64 != null) {
            parts.add({'inline_data': {'mime_type': m.imageMimeType ?? 'image/jpeg', 'data': m.imageBase64}});
          }
          return {'role': m.role == 'assistant' ? 'model' : 'user', 'parts': parts};
        }).toList();
        final response = await http.post(uri, headers: {'x-goog-api-key': _apiKey, 'Content-Type': 'application/json'}, body: jsonEncode({'systemInstruction': {'parts': [{'text': _creatorInstruction}]}, 'contents': history, 'generationConfig': {'temperature': 0.7}})).timeout(const Duration(seconds: 60));
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        if (response.statusCode < 200 || response.statusCode >= 300) { final error = data['error']; throw Exception(error is Map ? error['message'] : response.body); }
        final candidates = data['candidates'] as List?;
        final candidate = candidates != null && candidates.isNotEmpty ? candidates.first : null;
        final content = candidate is Map ? candidate['content'] : null;
        final parts = content is Map ? content['parts'] as List? : null;
        answer = parts == null ? 'Empty response from model.' : parts.map((p) => p['text']?.toString() ?? '').join();
      } else {
        final uri = Uri.parse(root + '/chat/completions');
        final apiMessages = <Map<String, dynamic>>[
          {'role': 'system', 'content': _creatorInstruction},
          ..._messages.map((m) {
            if (m.imageBase64 == null) return {'role': m.role, 'content': m.content};
            return {
              'role': m.role,
              'content': [
                {'type': 'text', 'text': m.content},
                {'type': 'image_url', 'image_url': {'url': 'data:${m.imageMimeType ?? 'image/jpeg'};base64,${m.imageBase64}'}},
              ],
            };
          }),
        ];
        final response = await http.post(uri, headers: {'Authorization': 'Bearer ' + _apiKey, 'Content-Type': 'application/json', if (_provider == 'OpenRouter') 'X-Title': 'MAK.AI'}, body: jsonEncode({'model': _model, 'messages': apiMessages, 'temperature': 0.7})).timeout(const Duration(seconds: 60));
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        if (response.statusCode < 200 || response.statusCode >= 300) { final error = data['error']; throw Exception(error is Map ? error['message'] : response.body); }
        final choices = data['choices'] as List?;
        answer = choices != null && choices.isNotEmpty ? choices.first['message']['content']?.toString() ?? 'Empty response from model.' : 'Empty response from model.';
      }
      if (!mounted) return;
      setState(() => _messages.add(ChatMessage('assistant', answer)));
      await _persistCurrentChat();
    } catch (e) {
      if (!mounted) return;
      setState(() => _messages.add(ChatMessage('assistant', 'Request failed: ' + e.toString())));
      await _persistCurrentChat();
    } finally {
      if (mounted) { setState(() => _sending = false); _jumpToBottom(); }
    }
  }
  void _jumpToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: Drawer(
        backgroundColor: const Color(0xFF1B1C29),
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(18, 18, 18, 12),
                child: Text('Chat History', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: FilledButton.icon(
                  onPressed: _newChat,
                  icon: const Icon(Icons.add),
                  label: const Text('New chat'),
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: _history.isEmpty
                  ? const Center(child: Text('No saved chats yet', style: TextStyle(color: Colors.white54)))
                  : ListView.builder(
                      itemCount: _history.length,
                      itemBuilder: (context, index) {
                        final chat = _history[index];
                        return ListTile(
                          selected: chat.id == _activeChatId,
                          leading: const Icon(Icons.chat_bubble_outline, size: 20),
                          title: Text(chat.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                          onTap: () => _openChat(chat),
                          trailing: PopupMenuButton<String>(
                            onSelected: (value) {
                              if (value == 'rename') _renameChat(chat);
                              if (value == 'delete') _deleteChat(chat);
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'rename', child: Text('Rename')),
                              PopupMenuItem(value: 'delete', child: Text('Delete')),
                            ],
                          ),
                        );
                      },
                    ),
              ),
            ],
          ),
        ),
      ),
      appBar: AppBar(
        leading: Builder(builder: (context) => IconButton(
          tooltip: 'Chat history',
          icon: const Icon(Icons.menu),
          onPressed: () => Scaffold.of(context).openDrawer(),
        )),
        title: const Row(
          children: [
            Icon(Icons.auto_awesome, color: Color(0xFFA99EFF)),
            SizedBox(width: 9),
            Text('MAK.AI', style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'New chat',
            onPressed: _newChat,
            icon: const Icon(Icons.add_comment_outlined),
          ),
          IconButton(
            tooltip: 'API settings',
            onPressed: _openSettings,
            icon: const Icon(Icons.tune),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Text(
              '$_provider • $_model',
              style: const TextStyle(color: Colors.white54, fontSize: 12),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            child: _messages.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.auto_awesome,
                            size: 54, color: Color(0xFFA99EFF)),
                        const SizedBox(height: 16),
                        const Text('What can I help you with?',
                            style: TextStyle(
                                fontSize: 20, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 8),
                        const Text('Connect an API and start chatting.',
                            style: TextStyle(color: Colors.white54)),
                        const SizedBox(height: 18),
                        OutlinedButton.icon(
                          onPressed: _openSettings,
                          icon: const Icon(Icons.key),
                          label: const Text('Connect API'),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(16),
                    itemCount: _messages.length + (_sending ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index == _messages.length) {
                        return const Padding(
                          padding: EdgeInsets.all(12),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text('MAK.AI is thinking…',
                                style: TextStyle(color: Colors.white54)),
                          ),
                        );
                      }
                      final message = _messages[index];
                      final isUser = message.role == 'user';
                      return Align(
                        alignment: isUser
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 330),
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: isUser
                                ? const Color(0xFF6657D9)
                                : const Color(0xFF242536),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (message.imageBase64 != null)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: Image.memory(base64Decode(message.imageBase64!), width: 240, fit: BoxFit.contain),
                                  ),
                                ),
                              if (message.content.isNotEmpty) SelectableText(message.content),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_selectedImageBytes != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(children: [
                        ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(_selectedImageBytes!, width: 72, height: 72, fit: BoxFit.cover)),
                        const SizedBox(width: 10),
                        const Expanded(child: Text('Image ready to send', style: TextStyle(color: Colors.white70))),
                        IconButton(onPressed: () => setState(() { _selectedImageBytes = null; _selectedImageMimeType = null; }), icon: const Icon(Icons.close)),
                      ]),
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      IconButton(onPressed: _sending ? null : _showImagePickerOptions, tooltip: 'Attach image', icon: const Icon(Icons.image_outlined)),
                      Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 5,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendMessage(),
                      decoration: InputDecoration(
                        hintText: 'Message MAK.AI…',
                        filled: true,
                        fillColor: const Color(0xFF242536),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 14),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                      IconButton.filled(
                        onPressed: _sending ? null : _sendMessage,
                        icon: const Icon(Icons.arrow_upward),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
