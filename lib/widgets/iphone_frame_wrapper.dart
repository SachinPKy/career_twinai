import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Memory-safe, responsive iPhone 16 Pro Shell Wrapper
class IPhoneFrameWrapper extends StatefulWidget {
  final Widget child;

  const IPhoneFrameWrapper({super.key, required this.child});

  @override
  State<IPhoneFrameWrapper> createState() => _IPhoneFrameWrapperState();
}

class _IPhoneFrameWrapperState extends State<IPhoneFrameWrapper> {
  bool _enableIPhoneFrame = true;
  String _currentTime = '';
  Timer? _timer;
  bool _isIslandExpanded = false;
  int _colorIndex = 0;
  double _scaleMultiplier = 1.0;
  bool _autoFitScreen = true;

  final List<Map<String, dynamic>> _frameThemes = [
    {'name': 'Natural Titanium', 'color': const Color(0xFF2C2C2E)},
    {'name': 'Space Black', 'color': const Color(0xFF1C1C1C)},
    {'name': 'Deep Purple', 'color': const Color(0xFF2B2038)},
    {'name': 'Desert Gold', 'color': const Color(0xFF3B3026)},
  ];

  @override
  void initState() {
    super.initState();
    _updateTime();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _updateTime());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _updateTime() {
    final now = DateTime.now();
    final hour = now.hour % 12 == 0 ? 12 : now.hour % 12;
    final minute = now.minute.toString().padLeft(2, '0');
    final formatted = '$hour:$minute';
    if (formatted != _currentTime && mounted) {
      setState(() {
        _currentTime = formatted;
      });
    }
  }

  void _cycleColorTheme() {
    setState(() {
      _colorIndex = (_colorIndex + 1) % _frameThemes.length;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDesktopOrWeb = kIsWeb ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.linux;

    final mediaQueryData = MediaQuery.of(context);
    final isNarrowScreen = mediaQueryData.size.width < 500;

    if (!isDesktopOrWeb || !_enableIPhoneFrame || isNarrowScreen) {
      return widget.child;
    }

    return Material(
      type: MaterialType.transparency,
      child: Container(
        color: const Color(0xFF0F172A),
        child: Stack(
          children: [
          // Background Gradient Wallpaper
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, -0.2),
                  radius: 1.2,
                  colors: [
                    Color(0xFF1E1B4B),
                    Color(0xFF0F172A),
                    Color(0xFF020617),
                  ],
                ),
              ),
            ),
          ),

          // Main Layout Column
          Positioned.fill(
            child: SafeArea(
              child: Column(
                children: [
                  // Top Desktop Navigation Control Bar
                  _buildTopControlBar(),

                  // Centered iPhone Mockup Device
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4.0, horizontal: 12.0),
                        child: FittedBox(
                          fit: _autoFitScreen ? BoxFit.contain : BoxFit.scaleDown,
                          child: _buildIPhoneDevice(mediaQueryData),
                        ),
                      ),
                    ),
                  ),

                  // Bottom Info Bar
                  _buildBottomInfoBar(),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

  Widget _buildTopControlBar() {
    final activeTheme = _frameThemes[_colorIndex];
    final bezelColor = activeTheme['color'] as Color;
    final themeName = activeTheme['name'] as String;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.12)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Branding
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFF6366F1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.phone_iphone, size: 18, color: Colors.white),
              ),
              const SizedBox(width: 10),
              const Text(
                'CareerTwin iOS Simulator',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'iPhone 16 Pro',
                  style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),

          // Theme & View Controls
          Row(
            children: [
              // Theme Selector Tap Button
              InkWell(
                onTap: _cycleColorTheme,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: bezelColor,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white54),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        themeName,
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.palette_outlined, color: Colors.white70, size: 14),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 10),

              // Auto-Fit / Scale Selector Button
              InkWell(
                onTap: () {
                  setState(() {
                    if (_autoFitScreen) {
                      _autoFitScreen = false;
                      _scaleMultiplier = 1.0;
                    } else if (_scaleMultiplier < 1.1) {
                      _scaleMultiplier = 1.25;
                    } else if (_scaleMultiplier < 1.35) {
                      _scaleMultiplier = 1.5;
                    } else {
                      _autoFitScreen = true;
                    }
                  });
                },
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: _autoFitScreen
                        ? const Color(0xFF10B981).withOpacity(0.25)
                        : Colors.white.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _autoFitScreen
                          ? const Color(0xFF10B981).withOpacity(0.6)
                          : Colors.transparent,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _autoFitScreen ? Icons.fit_screen : Icons.aspect_ratio,
                        color: _autoFitScreen ? const Color(0xFF34D399) : Colors.white70,
                        size: 14,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _autoFitScreen
                            ? 'Maximized (Auto-Fit)'
                            : 'Size: ${(_scaleMultiplier * 100).toInt()}%',
                        style: TextStyle(
                          color: _autoFitScreen ? const Color(0xFF34D399) : Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 10),

              // Fullscreen / Frame Toggle
              InkWell(
                onTap: () {
                  setState(() {
                    _enableIPhoneFrame = !_enableIPhoneFrame;
                  });
                },
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withOpacity(0.3),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF6366F1).withOpacity(0.5)),
                  ),
                  child: Row(
                    children: const [
                      Icon(Icons.fullscreen, color: Colors.white, size: 16),
                      SizedBox(width: 6),
                      Text(
                        'Full Screen Mode',
                        style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildIPhoneDevice(MediaQueryData parentMediaQuery) {
    final activeTheme = _frameThemes[_colorIndex];
    final bezelColor = activeTheme['color'] as Color;

    // Use standard iPhone logical width/height (393 x 852 - iPhone 16 Pro aspect ratio)
    final baseWidth = 393.0;
    final baseHeight = 852.0;

    final deviceWidth = baseWidth * (_autoFitScreen ? 1.15 : _scaleMultiplier);
    final deviceHeight = baseHeight * (_autoFitScreen ? 1.15 : _scaleMultiplier);
    final borderRadius = 48.0 * (_autoFitScreen ? 1.15 : _scaleMultiplier);

    return Container(
      width: deviceWidth + (20 * (_autoFitScreen ? 1.15 : _scaleMultiplier)),
      height: deviceHeight + (20 * (_autoFitScreen ? 1.15 : _scaleMultiplier)),
      decoration: BoxDecoration(
        color: bezelColor,
        borderRadius: BorderRadius.circular(borderRadius + (8 * (_autoFitScreen ? 1.15 : _scaleMultiplier))),
        border: Border.all(
          color: Colors.white.withOpacity(0.25),
          width: 2.5 * (_autoFitScreen ? 1.15 : _scaleMultiplier),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6366F1).withOpacity(0.3),
            blurRadius: 40,
            spreadRadius: 4,
          ),
          BoxShadow(
            color: Colors.black.withOpacity(0.6),
            blurRadius: 30,
            offset: const Offset(0, 15),
          ),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Hardware Buttons
          Positioned(
            left: -5 * (_autoFitScreen ? 1.15 : _scaleMultiplier),
            top: 95 * (_autoFitScreen ? 1.15 : _scaleMultiplier),
            child: _buildHardwareButton(bezelColor, width: 4 * (_autoFitScreen ? 1.15 : _scaleMultiplier), height: 24 * (_autoFitScreen ? 1.15 : _scaleMultiplier)),
          ),
          Positioned(
            left: -5 * (_autoFitScreen ? 1.15 : _scaleMultiplier),
            top: 135 * (_autoFitScreen ? 1.15 : _scaleMultiplier),
            child: _buildHardwareButton(bezelColor, width: 4 * (_autoFitScreen ? 1.15 : _scaleMultiplier), height: 42 * (_autoFitScreen ? 1.15 : _scaleMultiplier)),
          ),
          Positioned(
            left: -5 * (_autoFitScreen ? 1.15 : _scaleMultiplier),
            top: 190 * (_autoFitScreen ? 1.15 : _scaleMultiplier),
            child: _buildHardwareButton(bezelColor, width: 4 * (_autoFitScreen ? 1.15 : _scaleMultiplier), height: 42 * (_autoFitScreen ? 1.15 : _scaleMultiplier)),
          ),
          Positioned(
            right: -5 * (_autoFitScreen ? 1.15 : _scaleMultiplier),
            top: 150 * (_autoFitScreen ? 1.15 : _scaleMultiplier),
            child: _buildHardwareButton(bezelColor, width: 4 * (_autoFitScreen ? 1.15 : _scaleMultiplier), height: 55 * (_autoFitScreen ? 1.15 : _scaleMultiplier)),
          ),

          // Inner Screen Frame
          Padding(
            padding: EdgeInsets.all(7.0 * (_autoFitScreen ? 1.15 : _scaleMultiplier)),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(borderRadius),
              child: Container(
                color: Colors.black,
                child: Stack(
                  children: [
                    // Main App Content inside iPhone Screen Viewport with custom MediaQuery
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 44, bottom: 16),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: MediaQuery(
                            data: parentMediaQuery.copyWith(
                              size: Size(deviceWidth, deviceHeight - 60),
                              padding: const EdgeInsets.only(top: 44, bottom: 16),
                              devicePixelRatio: 2.0,
                            ),
                            child: widget.child,
                          ),
                        ),
                      ),
                    ),

                    // iOS Top Status Bar
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: 48,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        color: Colors.black.withOpacity(0.85),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _currentTime.isEmpty ? '9:41' : _currentTime,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                fontFamily: 'SF Pro Text',
                              ),
                            ),
                            Row(
                              children: [
                                const Icon(Icons.signal_cellular_alt, color: Colors.white, size: 14),
                                const SizedBox(width: 5),
                                const Icon(Icons.wifi, color: Colors.white, size: 14),
                                const SizedBox(width: 6),
                                Container(
                                  width: 22,
                                  height: 11,
                                  padding: const EdgeInsets.all(1.5),
                                  decoration: BoxDecoration(
                                    border: Border.all(color: Colors.white.withOpacity(0.8), width: 1.2),
                                    borderRadius: BorderRadius.circular(3.5),
                                  ),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(1.5),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Dynamic Island
                    Positioned(
                      top: 10,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: GestureDetector(
                          onTap: () {
                            setState(() {
                              _isIslandExpanded = !_isIslandExpanded;
                            });
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeOutBack,
                            width: _isIslandExpanded ? 240 : 115,
                            height: _isIslandExpanded ? 50 : 28,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.black,
                              borderRadius: BorderRadius.circular(_isIslandExpanded ? 24 : 16),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.8),
                                  blurRadius: 8,
                                ),
                              ],
                            ),
                            child: _isIslandExpanded
                                ? Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                        children: const [
                                          Icon(Icons.auto_awesome, color: Color(0xFF818CF8), size: 16),
                                          SizedBox(width: 6),
                                          Text(
                                            'CareerTwin AI',
                                            style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                          ),
                                        ],
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: Colors.greenAccent.withOpacity(0.2),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: const Text(
                                          'Online',
                                          style: TextStyle(color: Colors.greenAccent, fontSize: 9, fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    ],
                                  )
                                : Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Container(
                                        width: 10,
                                        height: 10,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFF1C1C1E),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      Container(
                                        width: 6,
                                        height: 6,
                                        decoration: BoxDecoration(
                                          color: Colors.blueAccent.withOpacity(0.6),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                      ),
                    ),

                    // iOS Bottom Home Bar Line
                    Positioned(
                      bottom: 4,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Container(
                          width: 134,
                          height: 4.5,
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.8),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHardwareButton(Color bezelColor, {required double width, required double height}) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: bezelColor.withOpacity(0.9),
        borderRadius: BorderRadius.circular(2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.3),
            blurRadius: 2,
          ),
        ],
      ),
    );
  }

  Widget _buildBottomInfoBar() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.bolt, color: Color(0xFF818CF8), size: 14),
          const SizedBox(width: 6),
          Text(
            'Powered by CareerTwin AI Intelligence Platform',
            style: TextStyle(
              color: Colors.white.withOpacity(0.6),
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
