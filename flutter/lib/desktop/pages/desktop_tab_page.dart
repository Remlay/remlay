import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/desktop_home_page.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/desktop/widgets/home_colors.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/desktop/widgets/workspace.dart';
import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:get/get.dart';
import 'package:window_manager/window_manager.dart';
// import 'package:flutter/services.dart';

import '../../common/shared_state.dart';

class DesktopTabPage extends StatefulWidget {
  const DesktopTabPage({Key? key}) : super(key: key);

  @override
  State<DesktopTabPage> createState() => _DesktopTabPageState();

  // Keep the native title area on macOS and in compatibility mode. Incoming-only
  // windows have a separate fixed-size layout without a connection heading.
  static bool get inlineWindowControls =>
      isDesktop && !isMacOS && !kUseCompatibleUiMode && !bind.isIncomingOnly();

  static void onAddSetting(
      {SettingsTabKey initialPage = SettingsTabKey.general}) {
    try {
      DesktopTabController tabController = Get.find<DesktopTabController>();
      tabController.add(TabInfo(
          key: kTabLabelSettingPage,
          label: kTabLabelSettingPage,
          selectedIcon: Icons.build_sharp,
          unselectedIcon: Icons.build_outlined,
          page: DesktopSettingPage(
            key: const ValueKey(kTabLabelSettingPage),
            initialTabkey: initialPage,
          )));
    } catch (e) {
      debugPrintStack(label: '$e');
    }
  }
}

class _DesktopTabPageState extends State<DesktopTabPage> {
  final tabController = DesktopTabController(tabType: DesktopTabType.main);

  _DesktopTabPageState() {
    RemoteCountState.init();
    Get.put<DesktopTabController>(tabController);
    tabController.add(TabInfo(
        key: kTabLabelHomePage,
        label: kTabLabelHomePage,
        selectedIcon: Icons.home_sharp,
        unselectedIcon: Icons.home_outlined,
        closable: false,
        page: DesktopHomePage(
          key: const ValueKey(kTabLabelHomePage),
        )));
    if (bind.isIncomingOnly()) {
      tabController.onSelected = (key) {
        if (key == kTabLabelHomePage) {
          windowManager.setSize(getIncomingOnlyHomeSize());
          setResizable(false);
        } else {
          windowManager.setSize(getIncomingOnlySettingsSize());
          setResizable(true);
        }
      };
    }
  }

  @override
  void initState() {
    super.initState();
    // HardwareKeyboard.instance.addHandler(_handleKeyEvent);
  }

  /*
  bool _handleKeyEvent(KeyEvent event) {
    if (!mouseIn && event is KeyDownEvent) {
      print('key down: ${event.logicalKey}');
      shouldBeBlocked(_block, canBeBlocked);
    }
    return false; // allow it to propagate
  }
  */

  @override
  void dispose() {
    // HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    Get.delete<DesktopTabController>();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tabWidget = Container(
        child: Scaffold(
            backgroundColor: Theme.of(context).colorScheme.background,
            body: DesktopTab(
              controller: tabController,
              inlineWindowControls: DesktopTabPage.inlineWindowControls,
              tail: DesktopTabPage.inlineWindowControls
                  ? null
                  : Offstage(
                      offstage:
                          bind.isIncomingOnly() || bind.isDisableSettings(),
                      child: ActionIcon(
                        message: 'Settings',
                        icon: IconFont.menu,
                        onTap: DesktopTabPage.onAddSetting,
                        isClose: false,
                      ),
                    ),
            )));
    return isMacOS || kUseCompatibleUiMode
        ? tabWidget
        : Obx(
            () => DragToResizeArea(
              resizeEdgeSize: stateGlobal.resizeEdgeSize.value,
              enableResizeEdges: windowManagerEnableResizeEdges,
              child: tabWidget,
            ),
          );
  }
}

/// The page heading doubles as the drag target; the window buttons stay fixed
/// outside the page transition and the scrollable content.
class WorkspaceHeading extends StatelessWidget {
  final WorkspaceLayout layout;
  final bool settings;
  const WorkspaceHeading(
      {super.key, required this.layout, this.settings = false});

  @override
  Widget build(BuildContext context) {
    final colors = HomeColors.of(context);
    final inline = DesktopTabPage.inlineWindowControls;
    final label = translate(settings ? 'Settings' : 'Control Remote Desktop');
    return WorkspaceDragArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 8,
          top: layout.headingTop,
          right: inline ? 104 : 8,
        ),
        child: SizedBox(
          height: layout.headingHeight - layout.headingTop,
          child: Row(children: [
            if (settings)
              IconButton(
                tooltip: translate(kTabLabelHomePage),
                icon: const Icon(Icons.arrow_back_rounded, size: 20),
                onPressed: () => Get.find<DesktopTabController>()
                    .jumpToByKey(kTabLabelHomePage),
              ),
            Flexible(
                child: AutoSizeText(
              label,
              minFontSize: 14,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: MediaQuery.sizeOf(context).width < 550 ? 18 : 22,
                height: 1.25,
                fontWeight: FontWeight.w500,
                color: colors.text,
              ),
            )),
            if (!settings) ...[
              const SizedBox(width: 6),
              Tooltip(
                waitDuration: const Duration(milliseconds: 300),
                message: translate('id_input_tip'),
                child: Icon(Icons.help_outline_rounded,
                    size: 16, color: colors.muted),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

class WorkspaceDragArea extends StatelessWidget {
  final Widget child;
  const WorkspaceDragArea({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    if (!DesktopTabPage.inlineWindowControls) return child;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (_) => startDragging(true),
      onDoubleTap: () async {
        stateGlobal.setMaximized(await toggleMaximize(true));
      },
      child: child,
    );
  }
}
