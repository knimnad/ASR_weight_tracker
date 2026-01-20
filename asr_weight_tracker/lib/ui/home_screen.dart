import 'package:flutter/material.dart';
import 'package:asr_weight_tracker/ui/weight_measure_screen.dart';
import 'package:asr_weight_tracker/ui/persons_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F5F7),

      // ✅ Gradient reaches the very top
      extendBodyBehindAppBar: true,

      body: Column(
        children: [
          // ===== Header (Gradient + Logo) =====
          ClipRRect(
            borderRadius: const BorderRadius.only(
              bottomLeft: Radius.circular(28),
              bottomRight: Radius.circular(28),
            ),
            child: Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(
                18,
                // ✅ Add top padding equal to status bar height
                MediaQuery.of(context).padding.top + 18,
                18,
                18,
              ),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFF18D4D0), // teal
                    Color(0xFF54B65A), // green
                  ],
                ),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 10),

                  // Dark circle behind logo
                  Container(
                    width: 210,
                    height: 210,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      
                    ),
                    child: Center(
                      // White circle with icon
                      child: Container(
                        width: 220,
                        height: 220,
                        padding: const EdgeInsets.all(0),
                        decoration: BoxDecoration(
                          
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.12),
                              blurRadius: 18,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: ClipOval(
                          child: Transform.scale(
                            scale: 1.06, // small zoom to hide edge artifacts
                            child: Image.asset(
                              'assets/images/sayit.png',
                              fit: BoxFit.cover, // cover fills the circle fully
                              alignment: Alignment.center,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  Text(
                    'This is where your voice become data',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: Colors.white.withOpacity(0.95),
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 6),
                ],
              ),
            ),
          ),

          // ===== Body =====
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GradientText(
                    'Quick Actions',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                        ) ??
                        const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                        ),
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFF18D4D0), // teal
                        Color(0xFF54B65A), // green
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // ✅ Make both cards equal height
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _QuickActionCard(
                            minHeight: 150,
                            icon: Icons.mic,
                            iconColor: const Color(0xFF2ECC71),
                            title: 'Start Measure',
                            subtitle: 'Begin your voice',
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const WeightMeasureScreen(),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _QuickActionCard(
                            minHeight: 150,
                            icon: Icons.people,
                            iconColor: const Color(0xFFF4C430),
                            title: 'Persons & Analytics',
                            subtitle: 'View persons & stats',
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const PersonsScreen(),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),


                  const SizedBox(height: 14),

                  // ✅ Bottom advice card with green text
                  Container(
                    width: double.infinity,
                    height:200,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.06),
                          blurRadius: 18,
                          offset: const Offset(0, 10),
                        )
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'How to use',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w900,
                                color: Colors.red,
                              ),
                        ),
                        const SizedBox(height: 8),
                        _TipRow(
                          text:
                              'Tap the mic button to start.',
                        ),
                        const SizedBox(height: 6),
                        _TipRow(
                          text:
                              'Order: index __ value __.',
                        ),
                        const SizedBox(height: 6),
                        _TipRow(
                          text:
                              'After speaking, check the preview.',
                        ),
                        const SizedBox(height: 6),
                        _TipRow(
                          text:
                              'Saying “index” to resets',
                        ),
                      ],
                    ),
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
class GradientText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final Gradient gradient;

  const GradientText(
    this.text, {
    super.key,
    required this.style,
    required this.gradient,
  });

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      shaderCallback: (bounds) => gradient.createShader(
        Rect.fromLTWH(0, 0, bounds.width, bounds.height),
      ),
      child: Text(
        text,
        style: style.copyWith(color: Colors.white), // color comes from shader
      ),
    );
  }
}
class _QuickActionCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final double minHeight;

  const _QuickActionCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
    required this.minHeight,
  });

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Ink(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.06),
                  blurRadius: 18,
                  offset: const Offset(0, 10),
                )
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: iconColor,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, size: 30, color: Colors.white),
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: iconColor,
                        height: 1.15,
                      ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Colors.black.withOpacity(0.45),
                        fontWeight: FontWeight.w500,
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TipRow extends StatelessWidget {
  final String text;
  const _TipRow({required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 4),
          child: Icon(Icons.check_circle, size: 18, color: Colors.red),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Colors.black,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
          ),
        ),
      ],
    );
  }
}
