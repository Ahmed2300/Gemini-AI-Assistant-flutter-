import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'services/gemini_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await dotenv.load(fileName: ".env");
  } catch (e) {
    debugPrint('Error loading .env: $e');
    // Continue running, the service will handle missing key
  }
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Gemini AI Assistant',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: const MyHomePage(title: 'Gemini AI Assistant'),
    );
  }
}

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key, required this.title});

  final String title;

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  late final AudioRecorder _audioRecorder;
  late final GeminiService _geminiService;
  bool _isRecording = false;
  bool _isLoading = false;
  String _responseText = 'Press the button and speak...';

  @override
  void initState() {
    super.initState();
    _audioRecorder = AudioRecorder();
    try {
      _geminiService = GeminiService();
    } catch (e) {
      _responseText = 'Error initializing Gemini: $e';
    }
  }

  @override
  void dispose() {
    _audioRecorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    try {
      if (_isRecording) {
        // Stop recording
        final path = await _audioRecorder.stop();
        setState(() {
          _isRecording = false;
          _isLoading = true;
        });

        if (path != null) {
          final audioFile = File(path);
          final response = await _geminiService.sendMessage(audioFile);
          setState(() {
            _responseText = response;
          });
        }
      } else {
        // Start recording
        if (await _audioRecorder.hasPermission()) {
          final directory = await getApplicationDocumentsDirectory();
          final path = '${directory.path}/recording.m4a';

          await _audioRecorder.start(const RecordConfig(), path: path);
          setState(() {
            _isRecording = true;
            _responseText = 'Listening...';
          });
        } else {
          setState(() {
            _responseText = 'Microphone permission denied.';
          });
        }
      }
    } catch (e) {
      setState(() {
        _responseText = 'Error: $e';
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: Text(widget.title),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (_isLoading)
                const CircularProgressIndicator()
              else
                Expanded(
                  child: SingleChildScrollView(
                    child: Text(
                      _responseText,
                      style: Theme.of(context).textTheme.bodyLarge,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              const SizedBox(height: 30),
              GestureDetector(
                onLongPress: _toggleRecording, // Option 1: Long press
                onLongPressUp: _toggleRecording,
                child: FloatingActionButton.large(
                  onPressed: _toggleRecording, // Option 2: Tap to toggle
                  backgroundColor: _isRecording ? Colors.red : null,
                  child: Icon(_isRecording ? Icons.stop : Icons.mic),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                _isRecording ? 'Tap to Stop' : 'Tap to Speak',
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
