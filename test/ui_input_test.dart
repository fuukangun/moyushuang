import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moyushuang/core/constants.dart';
import 'package:moyushuang/core/theme/app_theme.dart';
import 'package:moyushuang/ui/forms/form_controllers.dart';
import 'package:moyushuang/ui/forms/form_fields.dart';
import 'package:moyushuang/ui/forms/input_formatters.dart';
import 'package:moyushuang/ui/pages/equipment_form_page.dart';
import 'package:moyushuang/ui/sheets/simple_sheets.dart';
import 'package:moyushuang/ui/widgets/common.dart';

void main() {
  group('PriceInputFormatter', () {
    TextEditingValue format(String oldText, String newText, {int? cursor}) {
      const formatter = PriceInputFormatter();
      return formatter.formatEditUpdate(
        TextEditingValue(
          text: oldText,
          selection: TextSelection.collapsed(offset: oldText.length),
        ),
        TextEditingValue(
          text: newText,
          selection: TextSelection.collapsed(offset: cursor ?? newText.length),
        ),
      );
    }

    test('只允许数字与最多两位小数', () {
      expect(format('', '12.345').text, '12.34');
      expect(format('', '1.2.3').text, '1.23');
      expect(format('', 'abc12.5').text, '12.5');
      expect(format('', '¥ 1,280.00').text, '1280.00');
      expect(format('', '12..3').text, '12.3');
    });

    test('整数最多 6 位，小数点前必须有数字', () {
      expect(format('', '1234567').text, '123456');
      expect(format('', '.5').text, '5');
    });

    test('合法输入保持原值与光标', () {
      const value = TextEditingValue(
        text: '12.34',
        selection: TextSelection.collapsed(offset: 2),
      );
      const formatter = PriceInputFormatter();
      expect(formatter.formatEditUpdate(value, value), value);
    });

    test('清洗非法字符后光标位置仍然合理', () {
      // 原始：1 2 . 3 . 4，光标在第 5 位（第二个点之后、4 之前）
      final result = format('12.34', '12.3.4', cursor: 5);
      expect(result.text, '12.34');
      expect(result.selection.baseOffset, 4);
    });
  });

  test('方案表单不再包含总时间', () {
    final controller = PlanFormController();
    addTearDown(controller.dispose);
    controller.name.text = '日常手冲';
    controller.setFilter(id: 'f1', name: 'Hario V60 02', type: FilterType.v60);
    controller.grind.text = '22 格';
    expect(controller.validate(), isEmpty);
    expect(controller.toDraft().totalTimeSeconds, isNull);
  });

  testWidgets('豆款处理法/烘焙程度为下拉选项，回购标签同一行', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = BeanFormController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: BeanFields(controller: controller, errors: const {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 是否回购三个标签同一行
    final y0 = tester.getCenter(find.text('未标记')).dy;
    expect(tester.getCenter(find.text('会回购')).dy, y0);
    expect(tester.getCenter(find.text('不会回购')).dy, y0);

    // 庄园/海拔/处理站：位于产地/产区与处理法之间，均为手动文本输入
    final yOrigin = tester.getCenter(find.text('产地/产区')).dy;
    final yEstate = tester.getCenter(find.text('庄园')).dy;
    final yAltitude = tester.getCenter(find.text('海拔')).dy;
    final yStation = tester.getCenter(find.text('处理站')).dy;
    final yProcess = tester.getCenter(find.text('请选择处理法')).dy;
    expect(yEstate, greaterThan(yOrigin));
    expect(yAltitude, greaterThan(yEstate));
    expect(yStation, greaterThan(yAltitude));
    expect(yProcess, greaterThan(yStation));

    Finder fieldWithHint(String hint) => find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.hintText == hint,
        );
    final estateField = fieldWithHint('例如 罕贝拉合作社（选填）');
    final altitudeField = fieldWithHint('例如 1900–2100m（选填）');
    final stationField = fieldWithHint('例如 罕贝拉处理站（选填）');
    expect(estateField, findsOneWidget);
    expect(altitudeField, findsOneWidget);
    expect(stationField, findsOneWidget);
    await tester.ensureVisible(estateField);
    await tester.enterText(estateField, '罕贝拉合作社');
    await tester.ensureVisible(altitudeField);
    await tester.enterText(altitudeField, '2000–2300m');
    await tester.ensureVisible(stationField);
    await tester.enterText(stationField, '罕贝拉处理站');
    await tester.pump();
    expect(controller.estate.text, '罕贝拉合作社');
    expect(controller.altitude.text, '2000–2300m');
    expect(controller.station.text, '罕贝拉处理站');
    expect(controller.isDirty, isTrue);

    // 处理法：下拉弹层最多显示 5 项，可滑动
    await tester.ensureVisible(find.text('请选择处理法'));
    await tester.tap(find.text('请选择处理法'));
    await tester.pumpAndSettle();
    expect(find.text('选择处理法'), findsOneWidget);
    expect(find.text('水洗').hitTestable(), findsOneWidget);
    expect(find.text('其它').hitTestable(), findsNothing);
    await tester.tap(find.text('水洗'));
    await tester.pumpAndSettle();
    expect(controller.selectedProcess, '水洗');
    expect(find.text('选择处理法'), findsNothing);

    // 烘焙程度：下拉选择
    await tester.ensureVisible(find.text('请选择烘焙程度'));
    await tester.tap(find.text('请选择烘焙程度'));
    await tester.pumpAndSettle();
    expect(find.text('选择烘焙程度'), findsOneWidget);
    // 烘焙程度共 6 项（含极浅烘），最多显示 5 项
    expect(find.text('极浅烘').hitTestable(), findsOneWidget);
    expect(find.text('浅烘').hitTestable(), findsOneWidget);
    expect(find.text('深烘').hitTestable(), findsNothing);
    await tester.tap(find.text('极浅烘'));
    await tester.pumpAndSettle();
    expect(controller.roastLevel, RoastLevel.extraLight);
    expect(find.text('选择烘焙程度'), findsNothing);

    // 再次打开并滑动选择最末项深烘
    await tester.ensureVisible(find.text('请选择烘焙程度'));
    await tester.tap(find.text('请选择烘焙程度'));
    await tester.pumpAndSettle();
    expect(find.text('选择烘焙程度'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('深烘').hitTestable(),
      48,
      scrollable: find.descendant(
        of: find.byType(SheetOptionList),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.tap(find.text('深烘'));
    await tester.pumpAndSettle();
    expect(controller.roastLevel, RoastLevel.dark);

    final draft = controller.toDraft();
    expect(draft.estate, '罕贝拉合作社');
    expect(draft.altitude, '2000–2300m');
    expect(draft.station, '罕贝拉处理站');
  });

  testWidgets('本袋状态三个选项同一行（参考是否回购），可选中切换', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = BagFormController(isNew: true);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: BagFields(controller: controller, errors: const {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final y = tester.getCenter(find.text('未开封')).dy;
    expect(tester.getCenter(find.text('在喝')).dy, y);
    expect(tester.getCenter(find.text('已喝完')).dy, y);
    // 三个选项等宽平铺（非 Wrap 自适应宽度）
    final x1 = tester.getCenter(find.text('未开封')).dx;
    final x2 = tester.getCenter(find.text('在喝')).dx;
    final x3 = tester.getCenter(find.text('已喝完')).dx;
    expect(x2 - x1, moreOrLessEquals(x3 - x2, epsilon: 1.0));

    await tester.tap(find.text('在喝'));
    await tester.pumpAndSettle();
    expect(controller.status, BagStatus.drinking);
    await tester.tap(find.text('已喝完'));
    await tester.pumpAndSettle();
    expect(controller.status, BagStatus.finished);
    expect(tester.getCenter(find.text('已喝完')).dy, y);
  });

  testWidgets('本袋规格只接受数字，价格只接受数字与小数', (tester) async {
    final controller = BagFormController(isNew: true);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: BagFields(controller: controller, errors: const {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final weightField = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == '例如 200',
    );
    final priceField = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == '例如 128.00',
    );

    await tester.enterText(weightField, '2a0b0g');
    await tester.pump();
    expect(controller.weight.text, '200');

    await tester.enterText(priceField, 'abc12.3.4元');
    await tester.pump();
    expect(controller.price.text, '12.34');

    await tester.enterText(priceField, '1234567');
    await tester.pump();
    expect(controller.price.text, '123456');
  });

  testWidgets('下拉选项列表最多显示 5 行，超出可滑动', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: SheetOptionList(
              itemHeight: 48,
              children: [
                for (var i = 0; i < 8; i++)
                  SheetOptionRow(label: '选项$i', selected: false, onTap: () {}),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.getSize(find.byType(ListView)).height, 48 * 5);
    expect(find.text('选项4').hitTestable(), findsOneWidget);
    expect(find.text('选项5').hitTestable(), findsNothing);

    await tester.drag(find.byType(ListView), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(find.text('选项7').hitTestable(), findsOneWidget);
  });

  testWidgets('选项不足 5 个时列表按内容收缩', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: SheetOptionList(
              itemHeight: 48,
              children: [
                for (var i = 0; i < 3; i++)
                  SheetOptionRow(label: '选项$i', selected: false, onTap: () {}),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(ListView)).height, 48 * 3);
  });

  testWidgets('选择购买渠道弹层最多显示 5 个选项，可滑动选择', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () async {
                  await showChannelSheet(context);
                },
                child: const Text('打开渠道'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开渠道'));
    await tester.pumpAndSettle();
    expect(find.text('选择购买渠道'), findsOneWidget);
    expect(find.text('不指定').hitTestable(), findsOneWidget);
    expect(find.text('小红书').hitTestable(), findsOneWidget);
    expect(find.text('拼多多').hitTestable(), findsNothing);

    await tester.drag(find.byType(ListView).last, const Offset(0, -320));
    await tester.pumpAndSettle();
    expect(find.text('其它').hitTestable(), findsOneWidget);
  });

  testWidgets('点击选择器打开弹层时收起输入焦点与软键盘', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  AppInput(controller: controller, hint: '例如 200'),
                  const SizedBox(height: 12),
                  PickerField(
                    value: null,
                    placeholder: '请选择豆款',
                    onTap: () async {
                      await showChannelSheet(context);
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), '200');
    await tester.pump();
    expect(controller.text, '200');
    expect(tester.testTextInput.isVisible, isTrue);
    final focused = FocusManager.instance.primaryFocus;
    expect(focused, isNotNull);

    await tester.tap(find.text('请选择豆款'));
    await tester.pumpAndSettle();
    expect(find.text('选择购买渠道'), findsOneWidget);
    expect(focused!.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);

    await tester.tap(find.text('淘宝'));
    await tester.pumpAndSettle();
  });

  testWidgets('添加装备页选择滤杯类型后收起名称焦点与软键盘', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const EquipmentFormPage(initialType: EquipmentType.filter),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final nameField = find.byType(TextField).first;
    await tester.tap(nameField);
    await tester.enterText(nameField, 'Hario V60 02');
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);
    final focused = FocusManager.instance.primaryFocus;
    expect(focused, isNotNull);

    await tester.tap(find.text('V60'));
    await tester.pumpAndSettle();
    expect(focused!.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
  });
}
