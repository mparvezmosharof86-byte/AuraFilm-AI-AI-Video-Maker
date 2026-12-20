import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:video_player/video_player.dart';
import 'package:chewie/chewie.dart';
import 'package:path_provider/path_provider.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AuraFilmApp());
}

class AuraFilmApp extends StatelessWidget {
  const AuraFilmApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AuraFilm AI',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,

      // লাইট থিম
      theme: ThemeData(
        brightness: Brightness.light,
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        primaryColor: const Color(0xFF7C3AED),
        colorScheme: const ColorScheme.light(
          primary: Color(0xFF7C3AED),
          secondary: Color(0xFF6366F1),
          surface: Colors.white,
          onSurface: Color(0xFF0F172A),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: Color(0xFF0F172A),
          elevation: 0,
          systemOverlayStyle: SystemUiOverlayStyle.dark,
        ),
      ),

      // ডার্ক থিম
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF090D16),
        primaryColor: const Color(0xFF8B5CF6),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF8B5CF6),
          secondary: Color(0xFF818CF8),
          surface: Color(0xFF111827),
          onSurface: Colors.white,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF111827),
          foregroundColor: Colors.white,
          elevation: 0,
          systemOverlayStyle: SystemUiOverlayStyle.light,
        ),
      ),

      home: const ChatScreen(),
    );
  }
}

class ChatMessage {
  final bool isUser;
  final String text;
  final String? videoUrl;
  final String? localVideoPath;
  final bool isLoading;

  ChatMessage({
    required this.isUser,
    required this.text,
    this.videoUrl,
    this.localVideoPath,
    this.isLoading = false,
  });
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _promptController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<ChatMessage> _messages = [];

  final String _backendUrl = "https://mparvezmosharof86-byte--pure-video-ai-fastapi-app.us-east.modal.run";
  String _deviceId = "loading...";
  String _userEmail = "user@aurafilm.ai";
  int _secondsLeft = 10;
  int _selectedDuration = 10;
  bool _isGenerating = false;

  @override
  void initState() {
    super.initState();
    _initDeviceAndStatus();
    _messages.add(ChatMessage(
      isUser: false,
      text: "স্বাগতম AuraFilm AI তে! 🎬\nআমি আপনার ভার্চুয়াল ভিডিও ডিরেক্টর। যেকোনো দৃশ্য বাংলায় বা ইংরেজিতে লিখুন, আমি সাউন্ডসহ আসল সিনেমাটিক ভিডিও তৈরি করে দেব!",
    ));
  }

  Future<void> _initDeviceAndStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final deviceInfo = DeviceInfoPlugin();
    String devId = "device_${DateTime.now().millisecondsSinceEpoch}";

    try {
      if (Platform.isAndroid) {
        final androidInfo = await deviceInfo.androidInfo;
        devId = androidInfo.id;
      }
    } catch (_) {}

    setState(() {
      _deviceId = devId;
      _userEmail = prefs.getString("email") ?? "user_${devId.substring(0, 6)}@gmail.com";
    });

    _fetchUserStatus();
  }

  Future<void> _fetchUserStatus() async {
    try {
      final res = await http.post(
        Uri.parse("$_backendUrl/user-status"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"user_id": _deviceId, "user_email": _userEmail}),
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(utf8.decode(res.bodyBytes));
        setState(() {
          _secondsLeft = data["seconds_remaining_today"] ?? 0;
        });
      }
    } catch (e) {
      debugPrint("Status error: $e");
    }
  }

  Future<void> _generateVideo() async {
    final prompt = _promptController.text.trim();
    if (prompt.isEmpty || _isGenerating) return;

    if (_secondsLeft < _selectedDuration) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("আজকের ফ্রি ব্যালেন্স শেষ! বাকি আছে মাত্র $_secondsLeft সেকেন্ড।"),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() {
      _isGenerating = true;
      _messages.add(ChatMessage(isUser: true, text: prompt));
      _messages.add(ChatMessage(
        isUser: false,
        text: "আপনার সিনেমাটিক ভিডিও ও Meta অডিও তৈরি হচ্ছে... (A100 GPU সক্রিয়)",
        isLoading: true,
      ));
      _promptController.clear();
    });

    _scrollToBottom();

    try {
      final res = await http.post(
        Uri.parse("$_backendUrl/generate"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "user_id": _deviceId,
          "user_email": _userEmail,
          "prompt": prompt,
          "duration_seconds": _selectedDuration,
        }),
      );

      _messages.removeWhere((m) => m.isLoading);

      if (res.statusCode == 200) {
        final data = jsonDecode(utf8.decode(res.bodyBytes));
        final videoUrl = data["video_url"];
        final newBalance = data["seconds_remaining_today"] ?? 0;

        final localPath = await _downloadAndCacheVideo(videoUrl);

        setState(() {
          _secondsLeft = newBalance;
          _messages.add(ChatMessage(
            isUser: false,
            text: "✅ আপনার ভিডিও সফলভাবে তৈরি হয়েছে!",
            videoUrl: videoUrl,
            localVideoPath: localPath,
          ));
        });
      } else {
        final err = jsonDecode(utf8.decode(res.bodyBytes));
        setState(() {
          _messages.add(ChatMessage(
            isUser: false,
            text: "❌ সমস্যা হয়েছে: ${err['detail'] ?? 'ভিডিও তৈরি ব্যর্থ হয়েছে'}",
          ));
        });
      }
    } catch (e) {
      _messages.removeWhere((m) => m.isLoading);
      setState(() {
        _messages.add(ChatMessage(
          isUser: false,
          text: "❌ নেটওয়ার্ক ত্রুটি: সার্ভারের সাথে সংযোগ করা যায়নি।",
        ));
      });
    } finally {
      setState(() => _isGenerating = false);
      _scrollToBottom();
    }
  }

  Future<String?> _downloadAndCacheVideo(String url) async {
    try {
      final response = await http.get(Uri.parse(url));
      final dir = await getApplicationDocumentsDirectory();
      final filename = "aurafilm_${DateTime.now().millisecondsSinceEpoch}.mp4";
      final file = File("${dir.path}/$filename");
      await file.writeAsBytes(response.bodyBytes);
      return file.path;
    } catch (_) {
      return null;
    }
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF7C3AED), Color(0xFF4F46E5)]),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.movie_filter_rounded, size: 20, color: Colors.white),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "AuraFilm AI",
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                Text(
                  "AI Video Director",
                  style: TextStyle(fontSize: 10, color: isDark ? Colors.grey : const Color(0xFF64748B)),
                ),
              ],
            ),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF064E3B) : const Color(0xFFDCFCE7),
              border: Border.all(color: isDark ? const Color(0xFF059669) : const Color(0xFF86EFAC)),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Icon(Icons.timer_outlined, size: 14, color: isDark ? const Color(0xFF34D399) : const Color(0xFF16A34A)),
                const SizedBox(width: 4),
                Text(
                  "$_secondsLeft s",
                  style: TextStyle(
                    color: isDark ? const Color(0xFF34D399) : const Color(0xFF16A34A),
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(16),
              itemCount: _messages.length,
              itemBuilder: (context, i) {
                final msg = _messages[i];
                return _buildChatBubble(msg, isDark);
              },
            ),
          ),
          _buildInputBar(isDark),
        ],
      ),
    );
  }

  Widget _buildChatBubble(ChatMessage msg, bool isDark) {
    Color bubbleBg;
    Color textColor;

    if (msg.isUser) {
      bubbleBg = const Color(0xFF7C3AED);
      textColor = Colors.white;
    } else {
      bubbleBg = isDark ? const Color(0xFF1E293B) : Colors.white;
      textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    }

    return Align(
      alignment: msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(14),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.82),
        decoration: BoxDecoration(
          color: bubbleBg,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(isDark ? 0.2 : 0.05),
              blurRadius: 8,
              offset: const Offset(0, 2),
            )
          ],
          border: (!msg.isUser && !isDark) ? Border.all(color: const Color(0xFFE2E8F0)) : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(msg.text, style: TextStyle(color: textColor, fontSize: 14, height: 1.4)),
            if (msg.isLoading) ...[
              const SizedBox(height: 12),
              const Center(child: SpinKitThreeBounce(color: Color(0xFF7C3AED), size: 22)),
            ],
            if (msg.localVideoPath != null || msg.videoUrl != null) ...[
              const SizedBox(height: 12),
              VideoPlayerBubble(
                videoPath: msg.localVideoPath,
                videoUrl: msg.videoUrl,
                isDark: isDark,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInputBar(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF111827) : Colors.white,
        border: Border(top: BorderSide(color: isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0))),
      ),
      child: SafeArea(
        child: Row(
          children: [
            GestureDetector(
              onTap: () {
                setState(() {
                  _selectedDuration = _selectedDuration == 10 ? 5 : 10;
                });
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1F2937) : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF7C3AED).withOpacity(0.4)),
                ),
                child: Text(
                  "$_selectedDuration s",
                  style: const TextStyle(color: Color(0xFF7C3AED), fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _promptController,
                style: TextStyle(color: isDark ? Colors.white : const Color(0xFF0F172A), fontSize: 14),
                decoration: InputDecoration(
                  hintText: "ভিডিওর দৃশ্য বর্ণনা করুন...",
                  hintStyle: TextStyle(color: isDark ? Colors.grey : const Color(0xFF94A3B8), fontSize: 13),
                  border: InputBorder.none,
                  filled: true,
                  fillColor: isDark ? const Color(0xFF1F2937) : const Color(0xFFF1F5F9),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF7C3AED))),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              icon: _isGenerating
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF7C3AED)))
                  : const Icon(Icons.send_rounded, color: Color(0xFF7C3AED)),
              onPressed: _isGenerating ? null : _generateVideo,
            ),
          ],
        ),
      ),
    );
  }
}

class VideoPlayerBubble extends StatefulWidget {
  final String? videoPath;
  final String? videoUrl;
  final bool isDark;

  const VideoPlayerBubble({super.key, this.videoPath, this.videoUrl, required this.isDark});

  @override
  State<VideoPlayerBubble> createState() => _VideoPlayerBubbleState();
}

class _VideoPlayerBubbleState extends State<VideoPlayerBubble> {
  VideoPlayerController? _videoController;
  ChewieController? _chewieController;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    if (widget.videoPath != null) {
      _videoController = VideoPlayerController.file(File(widget.videoPath!));
    } else if (widget.videoUrl != null) {
      _videoController = VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl!));
    }

    if (_videoController != null) {
      await _videoController!.initialize();
      _chewieController = ChewieController(
        videoPlayerController: _videoController!,
        autoPlay: false,
        looping: true,
        aspectRatio: _videoController!.value.aspectRatio,
        showControls: true,
      );
      if (mounted) setState(() {});
    }
  }

  Future<void> _saveToGallery() async {
    if (widget.videoPath == null) return;
    setState(() => _isSaving = true);
    try {
      final moviesDir = Directory('/storage/emulated/0/Movies/AuraFilm AI');
      if (!await moviesDir.exists()) {
        await moviesDir.create(recursive: true);
      }
      final filename = "aurafilm_${DateTime.now().millisecondsSinceEpoch}.mp4";
      await File(widget.videoPath!).copy("${moviesDir.path}/$filename");

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("✅ ভিডিওটি Movies/AuraFilm AI ফোল্ডারে সেভ হয়েছে!"),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (_) {
      try {
        final dlDir = Directory('/storage/emulated/0/Download');
        final filename = "aurafilm_${DateTime.now().millisecondsSinceEpoch}.mp4";
        await File(widget.videoPath!).copy("${dlDir.path}/$filename");
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("✅ ভিডিওটি Download ফোল্ডারে সেভ হয়েছে!"),
              backgroundColor: Colors.green,
            ),
          );
        }
      } catch (err) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("❌ সেভ ব্যর্থ: $err"), backgroundColor: Colors.red),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  void dispose() {
    _chewieController?.dispose();
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_chewieController == null || !_videoController!.value.isInitialized) {
      return const SizedBox(
        height: 180,
        child: Center(child: SpinKitCircle(color: Color(0xFF7C3AED), size: 36)),
      );
    }

    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: AspectRatio(
            aspectRatio: _videoController!.value.aspectRatio,
            child: Chewie(controller: _chewieController!),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: widget.isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
              foregroundColor: const Color(0xFF7C3AED),
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: widget.isDark ? const Color(0xFF1E293B) : const Color(0xFFCBD5E1)),
              ),
            ),
            icon: _isSaving
                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF7C3AED)))
                : const Icon(Icons.download_rounded, size: 16),
            label: Text(
              _isSaving ? "সেভ হচ্ছে..." : "📥 Save to Gallery",
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
            onPressed: _isSaving ? null : _saveToGallery,
          ),
        ),
      ],
    );
  }
}
