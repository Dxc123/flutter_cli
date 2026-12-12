import 'dart:io';

/// 让用户从 [options] 中选择一项，返回下标。
typedef Select = int Function(String title, List<String> options);

/// 需要用户输入但读不到（stdin 已关闭，如 CI 或 `< /dev/null`）。
class InputRequired implements Exception {
  final String message;
  const InputRequired(this.message);

  @override
  String toString() => message;
}

/// 在终端列出编号选项并读取选择；输入无效时重新询问，读不到输入时抛出 [InputRequired]。
int askChoice(String title, List<String> options) {
  stdout.writeln(title);
  for (var i = 0; i < options.length; i++) {
    stdout.writeln('  ${i + 1}) ${options[i]}');
  }
  while (true) {
    stdout.write('请输入编号 (1-${options.length}): ');
    final answer = stdin.readLineSync();
    if (answer == null) {
      stdout.writeln();
      throw InputRequired('需要选择「$title」，但没有可读取的输入');
    }
    final index = int.tryParse(answer.trim());
    if (index != null && index >= 1 && index <= options.length) {
      return index - 1;
    }
    stdout.writeln('无效的选择: ${answer.trim()}');
  }
}
