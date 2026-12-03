import 'dart:convert';

import 'package:flutter/material.dart';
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
  ChatMessage(this.role, this.content);
  final String role;
  final String content;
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
  final List<ChatMessage> _messages = [];
  bool _sending = false;
  String _provider = 'Groq';
  String _baseUrl = 'https://api.groq.com/openai/v1';
  String _model = 'llama-3.3-70b-versatile';
  String _apiKey = '';

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final key = await _secure.read(key: 'api_key') ?? '';
    if (!mounted) return;
    setState(() {
      _provider = prefs.getString('provider') ?? 'Groq';
      _baseUrl = prefs.getString('base_url') ??
          'https://api.groq.com/openai/v1';
      _model = prefs.getString('model') ?? 'llama-3.3-70b-versatile';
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
              StatefulBuilder(
                builder: (context, setSheetState) =>
                    DropdownButtonFormField<String>(
                  value: provider.text,
                  decoration: InputDecoration(
                    labelText: 'API Provider',
                    filled: true,
                    fillColor: const Color(0xFF292A3A),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'Groq', child: Text('Groq')),
                    DropdownMenuItem(
                        value: 'Google Gemini', child: Text('Google Gemini')),
                    DropdownMenuItem(
                        value: 'OpenRouter', child: Text('OpenRouter')),
                    DropdownMenuItem(value: 'Custom', child: Text('Custom API')),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    provider.text = value;
                    switch (value) {
                      case 'Groq':
                        baseUrl.text = 'https://api.groq.com/openai/v1';
                        model.text = 'llama-3.3-70b-versatile';
                        break;
                      case 'Google Gemini':
                        baseUrl.text = 'https://generativelanguage.googleapis.com/v1beta';
                        model.text = 'gemini-2.5-flash';
                        break;
                      case 'OpenRouter':
                        baseUrl.text = 'https://openrouter.ai/api/v1';
                        model.text = 'openrouter/free';
                        break;
                      case 'Custom':
                        baseUrl.text = '';
                        model.text = '';
                        break;
                    }
                    setSheetState(() {});
                  },
                ),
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

  Future<void> _sendMessage() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    if (_apiKey.isEmpty) {
      _openSettings();
      return;
    }

    setState(() {
      _messages.add(ChatMessage('user', text));
      _input.clear();
      _sending = true;
    });
    _jumpToBottom();

    try {
      late final http.Response response;
      late final String answer;
      final root = _baseUrl.replaceFirst(RegExp(r'/+
      if (!mounted) return;
      setState(() => _messages.add(ChatMessage('assistant', answer)));
    } catch (e) {
      if (!mounted) return;
      setState(() => _messages.add(
            ChatMessage('assistant', 'Request failed: ${e.toString()}'),
          ));
    } finally {
      if (mounted) {
        setState(() => _sending = false);
        _jumpToBottom();
      }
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

  void _newChat() {
    setState(() => _messages.clear());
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
      appBar: AppBar(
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
                          child: SelectableText(message.content),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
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
            ),
          ),
        ],
      ),
    );
  }
}
), '');

      if (_provider == 'Google Gemini') {
        final endpoint = Uri.parse(
          '$root/models/$_model:generateContent',
        );
        final history = _messages.where((m) => m.role != 'system').map((m) {
          return {
            'role': m.role == 'assistant' ? 'model' : 'user',
            'parts': [{'text': m.content}],
          };
        }).toList();
        response = await http.post(
          endpoint,
          headers: {
            'x-goog-api-key': _apiKey,
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'contents': history,
            'generationConfig': {'temperature': 0.7},
          }),
        ).timeout(const Duration(seconds: 60));

        final data = jsonDecode(response.body) as Map<String, dynamic>;
        if (response.statusCode < 200 || response.statusCode >= 300) {
          final error = data['error'];
          throw Exception(error is Map ? error['message'] : response.body);
        }
        final candidates = data['candidates'] as List?;
        final parts = candidates != null && candidates.isNotEmpty
            ? candidates.first['content']?['parts'] as List?
            : null;
        answer = parts
                ?.map((part) => part['text']?.toString() ?? '')
                .join()
                .trim()
                .isNotEmpty == true
            ? parts!.map((part) => part['text']?.toString() ?? '').join()
            : 'The model returned an empty response.';
      } else {
        final endpoint = Uri.parse('$root/chat/completions');
        response = await http.post(
          endpoint,
          headers: {
            'Authorization': 'Bearer $_apiKey',
            'Content-Type': 'application/json',
            if (_provider == 'OpenRouter') 'X-Title': 'MAK.AI',
          },
          body: jsonEncode({
            'model': _model,
            'messages': _messages
                .map((m) => {'role': m.role, 'content': m.content})
                .toList(),
            'temperature': 0.7,
          }),
        ).timeout(const Duration(seconds: 60));

        final data = jsonDecode(response.body) as Map<String, dynamic>;
        if (response.statusCode < 200 || response.statusCode >= 300) {
          final error = data['error'];
          throw Exception(error is Map ? error['message'] : response.body);
        }
        final choices = data['choices'] as List?;
        answer = choices != null && choices.isNotEmpty
            ? choices.first['message']['content']?.toString() ??
                'The model returned an empty response.'
            : 'The model returned an empty response.';
      }
      if (!mounted) return;
      setState(() => _messages.add(ChatMessage('assistant', answer)));
    } catch (e) {
      if (!mounted) return;
      setState(() => _messages.add(
            ChatMessage('assistant', 'Request failed: ${e.toString()}'),
          ));
    } finally {
      if (mounted) {
        setState(() => _sending = false);
        _jumpToBottom();
      }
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

  void _newChat() {
    setState(() => _messages.clear());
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
      appBar: AppBar(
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
                          child: SelectableText(message.content),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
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
            ),
          ),
        ],
      ),
    );
  }
}
