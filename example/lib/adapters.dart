import 'package:fl_doc_viewer/fl_doc_viewer.dart';

import 'adapters/inappwebview.dart';
import 'adapters/webview_all.dart';
import 'adapters/webview_flutter.dart';

const adapters = <String, DocWebViewAdapter>{
  'webview_flutter': FlutterDocWebView.new,
  'flutter_inappwebview': InAppDocWebView.new,
  'webview_all': AllDocWebView.new,
};
