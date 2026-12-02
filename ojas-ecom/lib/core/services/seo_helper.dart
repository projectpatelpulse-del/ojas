// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'dart:html' as html;
import 'dart:js' as js;

/// Senior Technical SEO Manager for OJAS INDIA
/// Handles Dynamic Canonical URLs, Robots Directives (noindex/follow for filters),
/// JSON-LD Structured Data, Semantic H1 Tags, and Google Tag Manager dataLayer Events.
class SeoHelper {
  static const String domain = 'https://ojasindia.com';

  /// Sets or updates the canonical link tag in <head>
  static void setCanonical(String canonicalPath) {
    if (!kIsWeb) return;
    try {
      // Ensure path starts with / and remove query parameters for canonical
      String cleanPath = canonicalPath.trim();
      if (cleanPath.contains('?')) {
        cleanPath = cleanPath.split('?').first;
      }
      if (cleanPath.endsWith('/') && cleanPath.length > 1) {
        cleanPath = cleanPath.substring(0, cleanPath.length - 1);
      }
      if (!cleanPath.startsWith('/')) {
        cleanPath = '/$cleanPath';
      }

      final String fullCanonicalUrl = cleanPath == '/' ? '$domain/' : '$domain$cleanPath';

      // Find or create <link rel="canonical">
      html.LinkElement? canonicalLink = html.document.head?.querySelector('link[rel="canonical"]') as html.LinkElement?;
      if (canonicalLink == null) {
        canonicalLink = html.LinkElement()
          ..rel = 'canonical'
          ..href = fullCanonicalUrl;
        html.document.head?.append(canonicalLink);
      } else {
        canonicalLink.href = fullCanonicalUrl;
      }
      debugPrint('[SEO] Canonical updated -> $fullCanonicalUrl');
    } catch (e) {
      debugPrint('[SEO] Error setting canonical: $e');
    }
  }

  /// Sets or updates the robots meta tag (e.g. "noindex, follow" for thin filter pages, or "index, follow" for canonicals)
  static void setRobotsDirective({bool noIndex = false}) {
    if (!kIsWeb) return;
    try {
      final String directive = noIndex ? 'noindex, follow' : 'index, follow';
      html.MetaElement? robotsMeta = html.document.head?.querySelector('meta[name="robots"]') as html.MetaElement?;
      if (robotsMeta == null) {
        robotsMeta = html.MetaElement()
          ..name = 'robots'
          ..content = directive;
        html.document.head?.append(robotsMeta);
      } else {
        robotsMeta.content = directive;
      }
      debugPrint('[SEO] Robots directive updated -> $directive');
    } catch (e) {
      debugPrint('[SEO] Error setting robots directive: $e');
    }
  }

  /// Updates or creates a semantic H1 tag in the DOM for search engine crawlers and screen readers
  static void setSemanticH1(String headingText) {
    if (!kIsWeb) return;
    try {
      if (headingText.trim().isEmpty) return;

      html.Element? existingH1 = html.document.body?.querySelector('#seo-page-h1');
      if (existingH1 == null) {
        existingH1 = html.HeadingElement.h1()
          ..id = 'seo-page-h1'
          ..style.position = 'absolute'
          ..style.width = '1px'
          ..style.height = '1px'
          ..style.padding = '0'
          ..style.margin = '-1px'
          ..style.overflow = 'hidden'
          ..style.clip = 'rect(0, 0, 0, 0)'
          ..style.whiteSpace = 'nowrap'
          ..style.border = '0';
        html.document.body?.append(existingH1);
      }
      existingH1.text = headingText.trim();
      debugPrint('[SEO] Semantic H1 updated -> "${headingText.trim()}"');
    } catch (e) {
      debugPrint('[SEO] Error setting semantic H1: $e');
    }
  }

  /// Injects or updates dynamic JSON-LD Structured Data
  static void setJsonLd(Map<String, dynamic> schemaData) {
    if (!kIsWeb) return;
    try {
      html.ScriptElement? script = html.document.head?.querySelector('#dynamic-seo-jsonld') as html.ScriptElement?;
      if (script == null) {
        script = html.ScriptElement()
          ..id = 'dynamic-seo-jsonld'
          ..type = 'application/ld+json';
        html.document.head?.append(script);
      }
      script.text = jsonEncode(schemaData);
      debugPrint('[SEO] JSON-LD Schema updated (${schemaData["@type"]})');
    } catch (e) {
      debugPrint('[SEO] Error setting JSON-LD: $e');
    }
  }

  /// Clears dynamic page JSON-LD (e.g. when leaving product or blog pages)
  static void clearDynamicJsonLd() {
    if (!kIsWeb) return;
    try {
      html.ScriptElement? script = html.document.head?.querySelector('#dynamic-seo-jsonld') as html.ScriptElement?;
      script?.remove();
    } catch (_) {}
  }

  /// Pushes a conversion purchase event into window.dataLayer for GTM
  /// Guaranteed deduplication via sessionStorage to prevent duplicate events on page reload
  static void trackPurchase({
    required String orderId,
    required double orderValue,
    String currency = 'INR',
    List<Map<String, dynamic>>? items,
  }) {
    if (!kIsWeb) return;
    try {
      final storageKey = 'gtm_purchase_tracked_$orderId';
      final alreadyTracked = html.window.sessionStorage[storageKey];
      if (alreadyTracked == 'true') {
        debugPrint('[GTM] Purchase $orderId already tracked in this session. Skipping duplicate.');
        return;
      }

      // Initialize dataLayer if not already present
      js.context.callMethod('eval', ['window.dataLayer = window.dataLayer || [];']);

      final Map<String, dynamic> purchasePayload = {
        'event': 'purchase',
        'ecommerce': {
          'transaction_id': orderId,
          'value': orderValue,
          'currency': currency,
          if (items != null && items.isNotEmpty) 'items': items,
        }
      };

      // Push to dataLayer using JavaScript interop
      final jsonStr = jsonEncode(purchasePayload);
      js.context.callMethod('eval', ['window.dataLayer.push(JSON.parse(\'$jsonStr\'));']);
      html.window.sessionStorage[storageKey] = 'true';
      debugPrint('[GTM] Purchase conversion pushed to dataLayer: Order #$orderId, Value: ₹$orderValue');
    } catch (e) {
      debugPrint('[GTM] Error pushing purchase event: $e');
    }
  }

  /// Pushes a lead generation event into window.dataLayer (e.g. Newsletter, Contact Ticket)
  static void trackLead({
    required String leadType,
    String? formName,
  }) {
    if (!kIsWeb) return;
    try {
      js.context.callMethod('eval', ['window.dataLayer = window.dataLayer || [];']);

      final Map<String, dynamic> leadPayload = {
        'event': 'generate_lead',
        'lead_type': leadType,
        if (formName != null) 'form_name': formName,
      };

      final jsonStr = jsonEncode(leadPayload);
      js.context.callMethod('eval', ['window.dataLayer.push(JSON.parse(\'$jsonStr\'));']);
      debugPrint('[GTM] Lead conversion pushed to dataLayer ($leadType)');
    } catch (e) {
      debugPrint('[GTM] Error pushing lead event: $e');
    }
  }

  /// Builds a BreadcrumbList Schema object
  static Map<String, dynamic> buildBreadcrumbs(List<Map<String, String>> crumbs) {
    return {
      "@context": "https://schema.org",
      "@type": "BreadcrumbList",
      "itemListElement": crumbs.asMap().entries.map((entry) {
        final index = entry.key + 1;
        final item = entry.value;
        final rawUrl = item['url'] ?? '';
        final fullUrl = rawUrl.startsWith('http') ? rawUrl : '$domain$rawUrl';
        return {
          "@type": "ListItem",
          "position": index,
          "name": item['name'] ?? '',
          "item": fullUrl,
        };
      }).toList(),
    };
  }
}
