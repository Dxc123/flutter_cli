import 'package:get/get.dart';

/// 主框架：底部 Tab 容器
class HomeController extends GetxController {
  final _currentIndex = 0.obs;

  int get currentIndex => _currentIndex.value;

  void changeTab(int index) => _currentIndex.value = index;
}
