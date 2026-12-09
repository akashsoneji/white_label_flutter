import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// How the chart page reaches the WebView.
abstract final class TenaxChartPage {
  /// When true, the page is read through the Flutter asset bundle and handed
  /// to the WebView as one document with the CSS and JS inlined, instead of
  /// the WebView opening the asset file itself.
  ///
  /// For host apps whose asset files the WebView cannot read directly (for
  /// example encrypted assets). Set it before the first chart is built.
  static bool loadThroughAssetBundle = false;

  static final Map<String, Future<InAppWebViewInitialData>> _pages =
      <String, Future<InAppWebViewInitialData>>{};

  /// The page at [indexAsset] (an `index.html` asset key) as inline data.
  ///
  /// Built once per asset and reused by every later chart.
  static Future<InAppWebViewInitialData> inline(String indexAsset) {
    return _pages[indexAsset] ??= _build(indexAsset).onError((
      Object error,
      StackTrace stack,
    ) {
      _pages.remove(indexAsset);
      Error.throwWithStackTrace(error, stack);
    });
  }

  static Future<InAppWebViewInitialData> _build(String indexAsset) async {
    final dir = indexAsset.substring(0, indexAsset.lastIndexOf('/') + 1);
    final parts = await Future.wait(<Future<String>>[
      rootBundle.loadString(indexAsset, cache: false),
      rootBundle.loadString('${dir}tenax-chart.css', cache: false),
      rootBundle.loadString('${dir}tenax-chart.umd.cjs', cache: false),
    ]);
    const cssTag = '<link rel="stylesheet" href="tenax-chart.css" />';
    const jsTag = '<script src="tenax-chart.umd.cjs"></script>';
    final html = parts[0];
    if (!html.contains(cssTag) || !html.contains(jsTag)) {
      throw StateError('Chart page $indexAsset has no CSS/JS tags to inline');
    }
    // A literal "</script" inside the bundle would end the inline tag early.
    final js = parts[2].replaceAll('</script', r'<\/script');
    final data = html
        .replaceFirst(cssTag, '<style>${parts[1]}</style>')
        .replaceFirst(jsTag, '<script>$js</script>');
    // Same address the WebView has when it opens the file itself, so the
    // chart keeps the same localStorage (saved layout and indicators).
    final url = WebUri.uri(_fileUri(indexAsset));
    return InAppWebViewInitialData(data: data, baseUrl: url, historyUrl: url);
  }

  static Uri _fileUri(String asset) {
    if (Platform.isAndroid) {
      return Uri.parse('file:///android_asset/flutter_assets/$asset');
    }
    final appDir = File(Platform.resolvedExecutable).parent.path;
    return Uri.file('$appDir/Frameworks/App.framework/flutter_assets/$asset');
  }
}
