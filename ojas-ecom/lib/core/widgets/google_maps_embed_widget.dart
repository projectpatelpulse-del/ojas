// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:ui_web' as ui_web;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
// ignore: depend_on_referenced_packages
import 'dart:html' as html;

int _mapIframeCounter = 0;

/// Official Google Maps Embed Widget for OJAS INDIA
/// Embeds the official Google Business Profile location:
/// Shop No 68,69, Prestige point, Sathe Colony, Shukrawar Peth, Pune, Maharashtra 411002
class GoogleMapsEmbedWidget extends StatefulWidget {
  final double height;
  final double? width;
  final BorderRadiusGeometry borderRadius;
  final bool showHeader;

  const GoogleMapsEmbedWidget({
    super.key,
    this.height = 350,
    this.width,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.showHeader = false,
  });

  static const String directMapUrl = 'https://maps.app.goo.gl/o5DBPxAU2hb2sVqs7';
  static const String addressText = 'Shop No 68,69, Prestige point, Sathe Colony, Shukrawar Peth, Pune, Maharashtra 411002';
  static const String embedUrl =
      'https://maps.google.com/maps?q=Shop+No+68,69,+Prestige+point,+Sathe+Colony,+Shukrawar+Peth,+Pune,+Maharashtra+411002&t=&z=16&ie=UTF8&iwloc=&output=embed';

  @override
  State<GoogleMapsEmbedWidget> createState() => _GoogleMapsEmbedWidgetState();
}

class _GoogleMapsEmbedWidgetState extends State<GoogleMapsEmbedWidget> {
  late final String _viewId;

  @override
  void initState() {
    super.initState();
    _viewId = 'google-maps-iframe-${_mapIframeCounter++}';

    if (kIsWeb) {
      ui_web.platformViewRegistry.registerViewFactory(_viewId, (int viewId) {
        final iframe = html.IFrameElement()
          ..src = GoogleMapsEmbedWidget.embedUrl
          ..style.width = '100%'
          ..style.height = '100%'
          ..style.border = 'none'
          ..style.borderRadius = '12px'
          ..setAttribute('loading', 'lazy')
          ..setAttribute('referrerpolicy', 'no-referrer-when-downgrade')
          ..setAttribute('aria-label', 'Google Maps Location of OJAS INDIA')
          ..setAttribute('title', 'OJAS INDIA Store Location');
        return iframe;
      });
    }
  }

  Future<void> _launchDirections() async {
    final uri = Uri.parse(GoogleMapsEmbedWidget.directMapUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: widget.width ?? double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: widget.borderRadius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.showHeader) _buildHeader(),
          SizedBox(
            height: widget.height,
            child: kIsWeb ? _buildWebEmbed() : _buildFallbackCard(),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      color: const Color(0xFFFBF8F5),
      child: Row(
        children: [
          const Icon(Icons.location_on, color: Color(0xFFB8860B), size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Visit Our Store in Pune',
              style: GoogleFonts.outfit(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF2D1810),
              ),
            ),
          ),
          InkWell(
            onTap: _launchDirections,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Open in Maps',
                  style: GoogleFonts.outfit(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFFB8860B),
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.open_in_new, size: 14, color: Color(0xFFB8860B)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWebEmbed() {
    return Stack(
      children: [
        HtmlElementView(viewType: _viewId),
        Positioned(
          bottom: 12,
          right: 12,
          child: Material(
            color: Colors.white,
            elevation: 4,
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              onTap: _launchDirections,
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.directions, color: Color(0xFFB8860B), size: 16),
                    const SizedBox(width: 6),
                    Text(
                      'Get Directions',
                      style: GoogleFonts.outfit(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF2D1810),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFallbackCard() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.store, color: Color(0xFFB8860B), size: 40),
            const SizedBox(height: 12),
            Text(
              'OJAS INDIA Flagship Store',
              style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              GoogleMapsEmbedWidget.addressText,
              textAlign: TextAlign.center,
              style: GoogleFonts.outfit(fontSize: 13, color: Colors.grey[700]),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: _launchDirections,
              icon: const Icon(Icons.directions, size: 16),
              label: const Text('Get Directions on Google Maps'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFB8860B),
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
