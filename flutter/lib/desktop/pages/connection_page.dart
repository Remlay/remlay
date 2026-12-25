// Main window connection controls.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/widgets/home_colors.dart';
import 'package:flutter_hbb/desktop/widgets/workspace.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:window_manager/window_manager.dart';
import 'package:flutter_hbb/models/peer_model.dart';

import '../../common.dart';
import '../../common/formatter/id_formatter.dart';
import '../../common/widgets/autocomplete.dart';
import '../../models/platform_model.dart';

class OnlineStatusWidget extends StatefulWidget {
  const OnlineStatusWidget({Key? key, this.onSvcStatusChanged})
      : super(key: key);

  final VoidCallback? onSvcStatusChanged;

  @override
  State<OnlineStatusWidget> createState() => _OnlineStatusWidgetState();
}

/// State for the connection page.
class _OnlineStatusWidgetState extends State<OnlineStatusWidget> {
  final _svcStopped = Get.find<RxBool>(tag: 'stop-service');
  final _svcIsUsingPublicServer = true.obs;
  Timer? _updateTimer;

  double get em => 14.0;
  double? get height => bind.isIncomingOnly() ? null : 36;

  void onUsePublicServerGuide() {
    const url = "https://github.com/Remlay/remlay-server";
    canLaunchUrlString(url).then((can) {
      if (can) {
        launchUrlString(url);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _updateTimer = periodic_immediate(Duration(seconds: 1), () async {
      updateStatus();
    });
  }

  @override
  void dispose() {
    _updateTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isIncomingOnly = bind.isIncomingOnly();
    startServiceWidget() => Offstage(
          offstage: !_svcStopped.value,
          child: InkWell(
                  onTap: () async {
                    await start_service(true);
                  },
                  child: Text(translate("Start service"),
                      style: TextStyle(
                          decoration: TextDecoration.underline, fontSize: em)))
              .marginOnly(left: em),
        );

    setupServerWidget() => Flexible(
          child: Offstage(
            offstage: !(!_svcStopped.value &&
                stateGlobal.svcStatus.value == SvcStatus.ready &&
                _svcIsUsingPublicServer.value),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(', ', style: TextStyle(fontSize: em)),
                Flexible(
                  child: InkWell(
                    onTap: onUsePublicServerGuide,
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            translate('setup_server_tip'),
                            style: TextStyle(
                                decoration: TextDecoration.underline,
                                fontSize: em),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              ],
            ),
          ),
        );

    basicWidget() => Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              height: 8,
              width: 8,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                color: _svcStopped.value ||
                        stateGlobal.svcStatus.value == SvcStatus.connecting
                    ? Color(0xFF8A8A8A)
                    : (stateGlobal.svcStatus.value == SvcStatus.ready
                        ? Color(0xFF3DDC84)
                        : Color.fromARGB(255, 224, 79, 95)),
              ),
            ).marginOnly(
                left: isIncomingOnly ? em : 0, right: isIncomingOnly ? em : 9),
            if (isIncomingOnly)
              SizedBox(width: 226, child: _buildConnStatusMsg())
            else
              Flexible(flex: 3, child: _buildConnStatusMsg()),
            // stop
            if (!isIncomingOnly) startServiceWidget(),
            // ready && public
            // No need to show the guide if is custom client.
            if (!isIncomingOnly) setupServerWidget(),
          ],
        );

    return Container(
      height: height,
      child: Obx(() => isIncomingOnly
          ? Column(
              children: [
                basicWidget(),
                Align(
                        child: startServiceWidget(),
                        alignment: Alignment.centerLeft)
                    .marginOnly(top: 2.0, left: 22.0),
              ],
            )
          : basicWidget()),
    ).paddingOnly(right: isIncomingOnly ? 8 : 0);
  }

  _buildConnStatusMsg() {
    widget.onSvcStatusChanged?.call();
    return Text(
      _svcStopped.value
          ? translate("Service is not running")
          : stateGlobal.svcStatus.value == SvcStatus.connecting
              ? translate("connecting_status")
              : stateGlobal.svcStatus.value == SvcStatus.notReady
                  ? translate("not_ready_status")
                  : translate('Ready'),
      maxLines: bind.isIncomingOnly() ? null : 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
          fontSize: 12,
          color:
              Theme.of(context).textTheme.titleLarge?.color?.withOpacity(0.55)),
    );
  }

  updateStatus() async {
    final status =
        jsonDecode(await bind.mainGetConnectStatus()) as Map<String, dynamic>;
    final statusNum = status['status_num'] as int;
    if (statusNum == 0) {
      stateGlobal.svcStatus.value = SvcStatus.connecting;
    } else if (statusNum == -1) {
      stateGlobal.svcStatus.value = SvcStatus.notReady;
    } else if (statusNum == 1) {
      stateGlobal.svcStatus.value = SvcStatus.ready;
    } else {
      stateGlobal.svcStatus.value = SvcStatus.notReady;
    }
    _svcIsUsingPublicServer.value = await bind.mainIsUsingPublicServer();
    try {
      stateGlobal.videoConnCount.value = status['video_conn_count'] as int;
    } catch (_) {}
  }
}

/// Connection page for connecting to a remote peer.
class ConnectionPage extends StatefulWidget {
  const ConnectionPage({super.key});

  @override
  State<ConnectionPage> createState() => _ConnectionPageState();
}

/// State for the connection page.
class _ConnectionPageState extends State<ConnectionPage>
    with SingleTickerProviderStateMixin, WindowListener {
  /// Controller for the id input bar.
  final _idController = IDTextEditingController();

  final RxBool _idInputFocused = false.obs;
  final _connectPressed = false.obs;
  final FocusNode _idFocusNode = FocusNode();
  final TextEditingController _idEditingController = TextEditingController();

  bool isWindowMinimized = false;

  final AllPeersLoader _allPeersLoader = AllPeersLoader();

  // https://github.com/flutter/flutter/issues/157244
  Iterable<Peer> _autocompleteOpts = [];

  @override
  void initState() {
    super.initState();
    _allPeersLoader.init(setState);
    _idFocusNode.addListener(onFocusChanged);
    if (_idController.text.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final lastRemoteId = await bind.mainGetLastRemoteId();
        if (lastRemoteId != _idController.id) {
          setState(() {
            _idController.id = lastRemoteId;
          });
        }
      });
    }
    Get.put<TextEditingController>(_idEditingController);
    Get.put<IDTextEditingController>(_idController);
    windowManager.addListener(this);
  }

  @override
  void dispose() {
    _idController.dispose();
    windowManager.removeListener(this);
    _allPeersLoader.clear();
    _idFocusNode.removeListener(onFocusChanged);
    _idFocusNode.dispose();
    _idEditingController.dispose();
    if (Get.isRegistered<IDTextEditingController>()) {
      Get.delete<IDTextEditingController>();
    }
    if (Get.isRegistered<TextEditingController>()) {
      Get.delete<TextEditingController>();
    }
    super.dispose();
  }

  @override
  void onWindowEvent(String eventName) {
    super.onWindowEvent(eventName);
    if (eventName == 'minimize') {
      isWindowMinimized = true;
    } else if (eventName == 'maximize' || eventName == 'restore') {
      if (isWindowMinimized && isWindows) {
        // windows can't update when minimized.
        Get.forceAppUpdate();
      }
      isWindowMinimized = false;
    }
  }

  @override
  void onWindowEnterFullScreen() {
    // Remove edge border by setting the value to zero.
    stateGlobal.resizeEdgeSize.value = 0;
  }

  @override
  void onWindowLeaveFullScreen() {
    // Restore edge border to default edge size.
    stateGlobal.resizeEdgeSize.value = stateGlobal.isMaximized.isTrue
        ? kMaximizeEdgeSize
        : windowResizeEdgeSize;
  }

  @override
  void onWindowClose() {
    super.onWindowClose();
    bind.mainOnMainWindowClose();
  }

  void onFocusChanged() {
    _idInputFocused.value = _idFocusNode.hasFocus;
    if (_idFocusNode.hasFocus) {
      if (_allPeersLoader.needLoad) {
        _allPeersLoader.getAllPeers();
      }

      final textLength = _idEditingController.value.text.length;
      // Select all to facilitate removing text, just following the behavior of address input of chrome.
      _idEditingController.selection =
          TextSelection(baseOffset: 0, extentOffset: textLength);
    }
  }

  @override
  Widget build(BuildContext context) => _buildRemoteIDTextField(context);

  /// Callback for the connect button.
  /// Connects to the selected peer.
  void onConnect(
      {bool isFileTransfer = false,
      bool isViewCamera = false,
      bool isTerminal = false,
      bool isTcpTunneling = false}) {
    var id = _idController.id;
    connect(context, id,
        isFileTransfer: isFileTransfer,
        isViewCamera: isViewCamera,
        isTerminal: isTerminal,
        isTcpTunneling: isTcpTunneling);
  }

  Widget _buildRemoteIDTextField(BuildContext context) {
    final colors = HomeColors.of(context);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(24),
      borderSide: BorderSide.none,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: SizedBox(
        key: const ValueKey('remote-id'),
        height: 46,
        child: LayoutBuilder(builder: (context, box) {
          final small = box.maxWidth < 360;
          final buttonWidth = small ? 86.0 : 130.0;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                  child: RawAutocomplete<Peer>(
                optionsBuilder: (TextEditingValue textEditingValue) {
                  if (textEditingValue.text == '') {
                    _autocompleteOpts = const Iterable<Peer>.empty();
                  } else if (_allPeersLoader.peers.isEmpty &&
                      !_allPeersLoader.isPeersLoaded) {
                    Peer emptyPeer = Peer(
                      id: '',
                      username: '',
                      hostname: '',
                      alias: '',
                      platform: '',
                      tags: [],
                      hash: '',
                      password: '',
                      forceAlwaysRelay: false,
                      rdpPort: '',
                      rdpUsername: '',
                      loginName: '',
                      device_group_name: '',
                      note: '',
                    );
                    _autocompleteOpts = [emptyPeer];
                  } else {
                    String textWithoutSpaces =
                        textEditingValue.text.replaceAll(" ", "");
                    if (int.tryParse(textWithoutSpaces) != null) {
                      textEditingValue = TextEditingValue(
                        text: textWithoutSpaces,
                        selection: textEditingValue.selection,
                      );
                    }
                    String textToFind = textEditingValue.text.toLowerCase();
                    _autocompleteOpts = _allPeersLoader.peers
                        .where((peer) =>
                            peer.id.toLowerCase().contains(textToFind) ||
                            peer.username.toLowerCase().contains(textToFind) ||
                            peer.hostname.toLowerCase().contains(textToFind) ||
                            peer.alias.toLowerCase().contains(textToFind))
                        .toList();
                    _allPeersLoader.queryOnlines(_autocompleteOpts);
                  }
                  return _autocompleteOpts;
                },
                focusNode: _idFocusNode,
                textEditingController: _idEditingController,
                fieldViewBuilder: (
                  BuildContext context,
                  TextEditingController fieldTextEditingController,
                  FocusNode fieldFocusNode,
                  VoidCallback onFieldSubmitted,
                ) {
                  updateTextAndPreserveSelection(
                      fieldTextEditingController, _idController.text);
                  return Obx(() => TextField(
                        autocorrect: false,
                        enableSuggestions: false,
                        keyboardType: TextInputType.visiblePassword,
                        focusNode: fieldFocusNode,
                        style: TextStyle(
                            fontFamily: 'WorkSans',
                            fontSize: 17,
                            height: 1.3,
                            letterSpacing: 0.6,
                            color: colors.text),
                        maxLines: 1,
                        textAlignVertical: TextAlignVertical.center,
                        cursorColor: colors.accent,
                        decoration: InputDecoration(
                            isDense: true,
                            constraints:
                                const BoxConstraints.tightFor(height: 46),
                            filled: true,
                            fillColor: colors.card,
                            prefixIconConstraints:
                                const BoxConstraints.tightFor(
                                    width: 42, height: 46),
                            prefixIcon: AnimatedScale(
                              scale: _idInputFocused.value ? 1.12 : 1,
                              duration: MediaQuery.disableAnimationsOf(context)
                                  ? Duration.zero
                                  : const Duration(milliseconds: 150),
                              curve: Curves.easeOutCubic,
                              child: Icon(Icons.desktop_windows_outlined,
                                  size: 18,
                                  color: _idInputFocused.value
                                      ? colors.accent
                                      : colors.muted),
                            ),
                            counterText: '',
                            hintText: _idInputFocused.value
                                ? null
                                : translate('Enter Remote ID'),
                            hintStyle: TextStyle(
                                fontSize: 14.5,
                                letterSpacing: 0,
                                color: colors.muted),
                            enabledBorder: border,
                            focusedBorder: border.copyWith(
                                borderSide: BorderSide(
                                    color: colors.accent.withOpacity(0.65),
                                    width: 1.2)),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 0)),
                        controller: fieldTextEditingController,
                        inputFormatters: [IDTextInputFormatter()],
                        onChanged: (v) {
                          _idController.id = v;
                        },
                        onSubmitted: (_) {
                          onConnect();
                        },
                      ).workaroundFreezeLinuxMint());
                },
                onSelected: (option) {
                  setState(() {
                    _idController.id = option.id;
                    FocusScope.of(context).unfocus();
                  });
                },
                optionsViewBuilder: (BuildContext context,
                    AutocompleteOnSelected<Peer> onSelected,
                    Iterable<Peer> options) {
                  options = _autocompleteOpts;
                  double maxHeight = options.length * 50;
                  if (options.length == 1) {
                    maxHeight = 52;
                  } else if (options.length == 3) {
                    maxHeight = 146;
                  } else if (options.length == 4) {
                    maxHeight = 193;
                  }
                  maxHeight = maxHeight.clamp(0, 200);

                  return Align(
                    alignment: Alignment.topLeft,
                    child: ScalePopIn(
                      alignment: Alignment.topLeft,
                      child: Container(
                          decoration: BoxDecoration(
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.3),
                                blurRadius: 5,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                          child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Material(
                                elevation: 4,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxHeight: maxHeight,
                                    maxWidth: (box.maxWidth - buttonWidth - 10)
                                        .clamp(0, 620),
                                  ),
                                  child: _allPeersLoader.peers.isEmpty &&
                                          !_allPeersLoader.isPeersLoaded
                                      ? Container(
                                          height: 80,
                                          child: Center(
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          ))
                                      : Padding(
                                          padding:
                                              const EdgeInsets.only(top: 5),
                                          child: ListView(
                                            children: options
                                                .map((peer) => PressScale(
                                                      hoverScale: 1.01,
                                                      pressedScaleX: 1.02,
                                                      pressedScaleY: 0.95,
                                                      child:
                                                          AutocompletePeerTile(
                                                              onSelect: () =>
                                                                  onSelected(
                                                                      peer),
                                                              peer: peer),
                                                    ))
                                                .toList(),
                                          ),
                                        ),
                                ),
                              ))),
                    ),
                  );
                },
              )),
              const SizedBox(width: 10),
              SizedBox(
                  width: buttonWidth, child: _connectButton(colors, small)),
            ],
          );
        }),
      ),
    );
  }

  Widget _connectButton(HomeColors colors, bool small) {
    PopupMenuItem<VoidCallback> option(
            IconData icon, String label, VoidCallback action) =>
        PopupMenuItem<VoidCallback>(
          value: action,
          height: 42,
          child: Row(children: [
            Icon(icon, color: colors.muted, size: 19),
            const SizedBox(width: 12),
            Flexible(
                child: Text(label,
                    style: TextStyle(color: colors.text, fontSize: 14))),
          ]),
        );
    final button = Material(
      color: colors.accent,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: Tooltip(
            message: translate('Connect'),
            child: InkWell(
              onTap: onConnect,
              onHighlightChanged: (pressed) => _connectPressed.value = pressed,
              hoverColor: colors.onAccent.withOpacity(.1),
              child: Center(
                  child: small
                      ? Icon(Icons.arrow_forward_rounded,
                          size: 20, color: colors.onAccent)
                      : Text(translate('Connect'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: colors.onAccent))),
            ),
          ),
        ),
        VerticalDivider(
            width: 1,
            indent: 12,
            endIndent: 12,
            color: colors.onAccent.withOpacity(.28)),
        Theme(
          data: Theme.of(context).copyWith(
            hoverColor: colors.onAccent.withOpacity(.1),
            highlightColor: colors.onAccent.withOpacity(.14),
            splashColor: colors.onAccent.withOpacity(.14),
          ),
          child: PopupMenuButton<VoidCallback>(
            tooltip: translate('More'),
            position: PopupMenuPosition.under,
            offset: const Offset(0, 6),
            color: colors.card,
            surfaceTintColor: Colors.transparent,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            popUpAnimationStyle: MediaQuery.disableAnimationsOf(context)
                ? AnimationStyle.noAnimation
                : AnimationStyle(
                    duration: const Duration(milliseconds: 160),
                    reverseDuration: const Duration(milliseconds: 100)),
            onSelected: (action) => action(),
            itemBuilder: (_) => [
              option(Icons.folder_outlined, translate('Transfer file'),
                  () => onConnect(isFileTransfer: true)),
              option(Icons.terminal_rounded, '${translate('Terminal')} (beta)',
                  () => onConnect(isTerminal: true)),
              option(Icons.videocam_outlined, translate('View camera'),
                  () => onConnect(isViewCamera: true)),
              if (isDesktop)
                option(Icons.lan_outlined, translate('TCP tunneling'),
                    () => onConnect(isTcpTunneling: true)),
            ],
            child: SizedBox(
                width: 39,
                child: Icon(Icons.expand_more_rounded,
                    color: colors.onAccent, size: 20)),
          ),
        ),
      ]),
    );
    return PressScale(
      hoverScale: 1.02,
      pressedScaleX: 1.035,
      pressedScaleY: 0.91,
      child: button,
    );
  }
}
