import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:video_player/video_player.dart';
import 'package:chewie/chewie.dart';
import 'package:path_provider/path_provider.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:gal/gal.dart';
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
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF090D16),
        primaryColor: const Color(0xFF7C3AED),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF7C3AED),
          secondary: Color(0xFF4F46E5),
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
      text: "স্বাগতম AuraFilm AI তে! 🎬\nআমি আপনার ভার্চুয়াল ভিডিও ডিরেক্টর। আপনি কী ধরনের ভিডিও বানাতে চান বর্ণনা দিন, আমি সাউন্ডসহ আসল সিনেমাটিক ভিডিও তৈরি করে দেব!",
    ));
  }

  Future<void> _initDeviceAndStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final deviceInfo = DeviceInfoPlugin();
    String devId = "unknown_device";

    try {
      if (Platform.isAndroid) {
        final androidInfo = await deviceInfo.androidInfo;
        devId = androidInfo.id;
      }
    } catch (_) {
      devId = "device_${DateTime.now().millisecondsSinceEpoch}";
    }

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

        // লোকাল মেমরিতে ডাউনলোড ও ক্যাশ সেভ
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
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF111827),
        elevation: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF7C3AED), Color(0xFF4F46E5)]),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.movie_creation_outlined, size: 20, color: Colors.white),
            ),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("AuraFilm AI", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                Text("AI Video Director", style: TextStyle(fontSize: 10, color: Colors.grey)),
              ],
            ),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF064E3B),
              border: Border.all(color: const Color(0xFF059669)),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                const Icon(Icons.timer_outlined, size: 14, color: Color(0xFF34D399)),
                const SizedBox(width: 4),
                Text("$_secondsLeft s", style: const TextStyle(color: Color(0xFF34D399), fontWeight: FontWeight.bold, fontSize: 12)),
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
                return _buildChatBubble(msg);
              },
            ),
          ),
          _buildInputBar(),
        ],
      ),
    );
  }

  Widget _buildChatBubble(ChatMessage msg) {
    return Align(
      alignment: msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(12),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.82),
        decoration: BoxDecoration(
          color: msg.isUser ? const Color(0xFF7C3AED) : const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(msg.text, style: const TextStyle(color: Colors.white, fontSize: 14)),
            if (msg.isLoading) ...[
              const SizedBox(height: 10),
              const Center(child: SpinKitThreeBounce(color: Colors.purpleAccent, size: 24)),
            ],
            if (msg.localVideoPath != null || msg.videoUrl != null) ...[
              const SizedBox(height: 10),
              VideoPlayerBubble(
                videoPath: msg.localVideoPath,
                videoUrl: msg.videoUrl,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInputBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: const Color(0xFF111827),
      child: SafeArea(
        child: Row(
          children: [
            // Duration selector
            GestureDetector(
              onTap: () {
                setState(() {
                  _selectedDuration = _selectedDuration == 10 ? 5 : 10;
                });
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF1F2937),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.purpleAccent.withOpacity(0.5)),
                ),
                child: Text("$_selectedDuration s", style: const TextStyle(color: Colors.purpleAccent, fontSize: 12, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _promptController,
                style: const TextStyle(color: Colors.white, fontSize: 14),
                decoration: InputDecoration(
                  hintText: "ভিডিওর দৃশ্য বর্ণনা করুন...",
                  hintStyle: const TextStyle(color: Colors.grey, fontSize: 13),
                  border: InputBorder.none,
                  filled: true,
                  fillColor: const Color(0xFF1F2937),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF7C3AED))),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              icon: _isGenerating ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.purpleAccent)) : const Icon(Icons.send_rounded, color: Color(0xFF7C3AED)),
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

  const VideoPlayerBubble({super.key, this.videoPath, this.videoUrl});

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
      await Gal.putVideo(widget.videoPath!, album: "AuraFilm AI");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("✅ ভিডিও গ্যালারিতে 'AuraFilm AI' ফোল্ডারে সেভ হয়েছে!"), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("❌ গ্যালারিতে সেভ ব্যর্থ: $e"), backgroundColor: Colors.red),
        );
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
        child: Center(child: SpinKitCircle(color: Colors.purpleAccent, size: 36)),
      );
    }

    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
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
              backgroundColor: const Color(0xFF0F172A),
              foregroundColor: const Color(0xFF38BDF8),
              padding: const EdgeInsets.symmetric(vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: const BorderSide(color: Color(0xFF1E293B))),
            ),
            icon: _isSaving ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.lightBlueAccent)) : const Icon(Icons.download_rounded, size: 16),
            label: Text(_isSaving ? "সেভ হচ্ছে..." : "📥 Save to Gallery", style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            onPressed: _isSaving ? null : _saveToGallery,
          ),
        ),
      ],
    );
  }
}
