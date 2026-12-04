import 'package:flutter/material.dart';

import '../controller.dart';
import '../model.dart';
import '../services/printing.dart';
import '../services/email_parser.dart';
import 'common.dart';
import 'december_theme.dart';
import 'email_dialogs.dart';
import 'manage.dart';
import 'order_editor.dart';
import 'reimport_orders.dart';
import 'expressive_theme.dart';
import 'update_countdown.dart';

class HomePage extends StatefulWidget {
  const HomePage(this.app, {super.key});
  final AppController app;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with RouteAware {
  final selected = <String>{},
      pendingSelected = <String>{},
      cabins = <String, String>{};
  String? expanded, expandedEmail;
  bool printing = false;
  AppController get app => widget.app;
  @override
  void initState() {
    super.initState();
    app.addListener(update);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      showStartupUpdate();
      if (app.store.migrationNotice != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(app.store.migrationNotice!),
            duration: const Duration(seconds: 15),
            showCloseIcon: true,
          ),
        );
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    appRouteObserver.unsubscribe(this);
    final route = ModalRoute.of(context);
    if (route != null) appRouteObserver.subscribe(this, route);
  }

  @override
  void didPopNext() => showStartupUpdate();

  void showStartupUpdate() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !app.updates.startupNoticePending ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      app.updates.startupNoticePending = false;
      showDialog(
        context: context,
        builder: (_) => ManageDialog(app, initialSection: 4),
      );
    });
  }

  void update() {
    showStartupUpdate();
    if (mounted) {
      setState(() {
        selected.removeWhere((id) => findById(app.data['orders'], id) == null);
        pendingSelected.removeWhere(
          (id) => findById(app.email.queue, id) == null,
        );
      });
    }
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    app.removeListener(update);
    super.dispose();
  }

  Future<void> run(Future<void> Function() task) async {
    try {
      await task();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  void settings() => showDialog(
    context: context,
    builder: (_) => ManageDialog(app, initialSection: 2),
  );

  Future<void> refreshOrders() async {
    if (!app.email.configured) {
      settings();
      return;
    }
    await run(() async {
      await app.email.check(resetTimer: true);
      if (mounted && app.email.error) {
        showError(
          context,
          'Update failed. Check your connection or settings under Settings.',
        );
      }
    });
  }

  Widget updateControl() {
    final mail = app.email;
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.secondaryContainer,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: Row(
        key: const ValueKey('update-control'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: mail.busy
                ? 'Updating…'
                : mail.error
                ? 'Update failed — retry'
                : 'Get orders',
            child: FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                shape: const RoundedRectangleBorder(),
              ),
              onPressed: mail.busy ? null : refreshOrders,
              icon: mail.busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        semanticsLabel: 'Updating',
                      ),
                    )
                  : Icon(
                      mail.error
                          ? Icons.sync_problem_outlined
                          : Icons.refresh_rounded,
                      color: mail.error
                          ? Theme.of(context).colorScheme.error
                          : null,
                    ),
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Get orders'),
                  const SizedBox(width: 12),
                  UpdateCountdown(mail),
                ],
              ),
            ),
          ),
          SizedBox(
            height: 24,
            child: VerticalDivider(
              width: 1,
              color: colors.onSecondaryContainer.withValues(alpha: .35),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Get orders options',
            enabled: !app.email.busy,
            style: IconButton.styleFrom(
              minimumSize: const Size(44, 44),
              shape: const RoundedRectangleBorder(),
              foregroundColor: colors.onSecondaryContainer,
              disabledForegroundColor: colors.onSecondaryContainer.withValues(
                alpha: .38,
              ),
            ),
            icon: const Icon(Icons.arrow_drop_down),
            onSelected: importOrders,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'today', child: Text('Get today’s orders')),
              PopupMenuItem(value: 'reimport', child: Text('Reimport orders…')),
            ],
          ),
        ],
      ),
    );
  }

  void edit([Json? order]) => showDialog(
    context: context,
    builder: (_) => OrderEditor(app, order: order),
  );

  Future<void> importOrders(String action) async {
    if (!app.email.configured) {
      settings();
      return;
    }
    if (action == 'today') {
      await run(() async {
        await app.email.check(resetTimer: true, reimport: true);
        if (!mounted) return;
        if (app.email.error) {
          showError(context, app.email.message);
        } else {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(app.email.message)));
        }
      });
    } else {
      final count = await showDialog<int>(
        context: context,
        builder: (_) => ReimportOrders(app.email),
      );
      if (mounted && count != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              count == 0
                  ? 'No orders added; the selected orders are already present.'
                  : '$count orders added to Pending orders.',
            ),
          ),
        );
      }
    }
  }

  Widget newOrderControl() => FilledButton.icon(
    onPressed: () => edit(),
    icon: const Icon(Icons.add),
    label: const Text('New order'),
  );

  Widget settingsControl() => OutlinedButton.icon(
    onPressed: () =>
        showDialog(context: context, builder: (_) => ManageDialog(app)),
    icon: const Icon(Icons.settings_outlined, size: 18),
    label: const Text('Settings'),
  );
  Widget printControl() {
    final enabled = !printing && rows(app.data['orders']).isNotEmpty;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton.icon(
            onPressed: enabled ? () => print('all') : null,
            icon: Icon(
              printing ? Icons.hourglass_top : Icons.print_outlined,
              size: 18,
            ),
            label: const Text('Print'),
          ),
          SizedBox(
            height: 24,
            child: VerticalDivider(
              width: 1,
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Print options',
            style: IconButton.styleFrom(minimumSize: const Size(44, 44)),
            enabled: enabled,
            onSelected: print,
            icon: const Icon(Icons.arrow_drop_down),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: selected.isEmpty ? 'orders' : 'selected',
                child: Text(
                  selected.isEmpty
                      ? 'Orders only'
                      : 'Print (${selected.length}) orders',
                ),
              ),
              const PopupMenuItem(
                value: 'schedule',
                child: Text('Delivery schedule'),
              ),
              const PopupMenuItem(value: 'timetable', child: Text('Timetable')),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> print(String mode) async {
    setState(() => printing = true);
    await run(() => Printing.print(app.data, mode, selected));
    if (mounted) setState(() => printing = false);
  }

  Future<void> deleteOrders() async {
    final all = selected.isEmpty;
    final count = all ? app.data['orders'].length : selected.length;
    if (count == 0) return;
    if (await confirm(
      context,
      'Delete $count orders?',
      all
          ? 'This deletes all accepted orders. Back up your data first if you may need it later.'
          : 'This deletes the selected accepted orders.',
    )) {
      await run(() async {
        app.edit((data) {
          if (all) {
            data['orders'] = <Json>[];
          } else {
            data['orders'].removeWhere((o) => selected.contains(o['id']));
          }
        });
        selected.clear();
      });
    }
  }

  Future<void> mergeOrders() async {
    final ids = {...selected};
    final orders = sortedOrders(app.data)
        .where((o) => ids.contains(o['id']))
        .toList();
    if (orders.length < 2) return;
    var primary = orders.first['id'] as String;
    final target = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: Text('Merge ${orders.length} orders?'),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Quantities are added together and comments are combined. Original guest details and emails remain available in the merged order.',
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: primary,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Keep cabin and delivery from',
                  ),
                  items: [
                    for (var i = 0; i < orders.length; i++)
                      DropdownMenuItem(
                        value: orders[i]['id'] as String,
                        child: Text(
                          '${i + 1}. ${orders[i]['room']} · ${orders[i]['slot']}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) => refresh(() => primary = value!),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, primary),
              child: const Text('Merge orders'),
            ),
          ],
        ),
      ),
    );
    if (target == null || !mounted) return;
    await run(() async {
      app.edit((data) => mergeSelectedOrders(data, ids, target));
      setState(() {
        selected.clear();
        expanded = target;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final data = app.data, orders = sortedOrders(data), mail = app.email;
    return Scaffold(
      body: DecemberScene(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 24, 24, 18),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 32,
                  runSpacing: 12,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SeasonalEggLogo(),
                        const SizedBox(width: 14),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Breakfast orders',
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const WinterDateDetail(),
                          ],
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children:
                          [
                                updateControl(),
                                printControl(),
                                settingsControl(),
                                OutlinedButton.icon(
                                  key: const ValueKey('toggle-festive-mode'),
                                  onPressed: () {
                                    try {
                                      app.setFestiveMode(
                                        !DecemberScope.active(context),
                                      );
                                    } catch (error) {
                                      showError(context, error);
                                    }
                                  },
                                  icon: Icon(
                                    DecemberScope.active(context)
                                        ? Icons.auto_awesome
                                        : Icons.auto_awesome_outlined,
                                  ),
                                  label: Text(
                                    DecemberScope.active(context)
                                        ? 'Festive: on'
                                        : 'Festive: off',
                                  ),
                                ),
                                if (selected.length >= 2)
                                  OutlinedButton.icon(
                                    onPressed: mergeOrders,
                                    icon: const Icon(Icons.merge),
                                    label: Text(
                                      'Merge selected (${selected.length})',
                                    ),
                                  ),
                                OutlinedButton.icon(
                                  onPressed: orders.isEmpty
                                      ? null
                                      : deleteOrders,
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Theme.of(context)
                                        .colorScheme
                                        .error,
                                    side: BorderSide(
                                      color: orders.isEmpty
                                          ? Theme.of(context)
                                                .colorScheme
                                                .outlineVariant
                                          : Theme.of(context).colorScheme.error,
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                  ),
                                  label: Text(
                                    selected.isEmpty
                                        ? 'Clear all orders'
                                        : 'Delete selected (${selected.length})',
                                  ),
                                ),
                                newOrderControl(),
                              ]
                              .map(
                                (button) =>
                                    SnowCap(button: true, child: button),
                              )
                              .toList(),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: settingsContentWidth + 56,
                    ),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(28, 20, 28, 24),
                      children: [
                        if (mail.queue.isEmpty) const WinterPendingEmpty(),
                        if (mail.queue.isNotEmpty) ...[
                          const SizedBox(height: 20),
                          pendingControls(),
                          const SizedBox(height: 10),
                          for (final entry in mail.sortedPending(
                            cabinIds: cabins,
                          ))
                            SnowCap(
                              key: ValueKey('snow-pending-${entry['id']}'),
                              seed: 'pending-${entry['id']}',
                              child: emailRow(entry),
                            ),
                          const SizedBox(height: 20),
                        ],
                        const SizedBox(height: 12),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          runSpacing: 8,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Checkbox(
                                  tristate: true,
                                  value: selected.isEmpty
                                      ? false
                                      : selected.length == orders.length
                                      ? true
                                      : null,
                                  onChanged: orders.isEmpty
                                      ? null
                                      : (_) => setState(() {
                                          if (selected.length ==
                                              orders.length) {
                                            selected.clear();
                                          } else {
                                            selected.addAll(
                                              orders.map(
                                                (o) => o['id'] as String,
                                              ),
                                            );
                                          }
                                        }),
                                ),
                                Text(
                                  'Orders · ${orders.length}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                                PopupMenuButton<String>(
                                  tooltip: 'Sort orders',
                                  initialValue: data['viewSort'] ?? 'room',
                                  onSelected: (mode) => run(() async {
                                    app.edit((d) => d['viewSort'] = mode);
                                  }),
                                  icon: const Icon(Icons.sort),
                                  itemBuilder: (_) => orderSortOptions.entries
                                      .map(
                                        (e) => CheckedPopupMenuItem(
                                          value: e.key,
                                          checked: data['viewSort'] == e.key,
                                          child: Text(e.value),
                                        ),
                                      )
                                      .toList(),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (orders.isEmpty)
                          Card(
                            elevation: 0,
                            child: Padding(
                              padding: const EdgeInsets.all(48),
                              child: Column(
                                children: [
                                  Icon(
                                    Icons.breakfast_dining_outlined,
                                    size: 48,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary,
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    'Ready for a new morning',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge,
                                  ),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'Add menu items in Settings, then create your first breakfast order.',
                                  ),
                                  const SizedBox(height: 20),
                                  FilledButton.icon(
                                    onPressed: () => edit(),
                                    icon: const Icon(Icons.add),
                                    label: const Text('New order'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        for (final order in orders)
                          SnowCap(
                            key: ValueKey('snow-order-${order['id']}'),
                            seed: 'order-${order['id']}',
                            child: orderRow(order),
                          ),
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget orderRow(Json order) {
    final open = expanded == order['id'];
    final qty = rows(order['lines'])
        .fold<num>(0, (sum, l) => sum + (l['qty'] as num));
    final colors = Theme.of(context).colorScheme;
    final comment = '${order['comment'] ?? ''}';
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : expressiveDuration,
      curve: const ExpressiveSpring(),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: selected.contains(order['id'])
            ? colors.primaryContainer.withValues(alpha: .45)
            : colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: selected.contains(order['id'])
              ? colors.primary
              : colors.outlineVariant,
        ),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 8, 10),
            child: Row(
              children: [
                Checkbox(
                  value: selected.contains(order['id']),
                  onChanged: (v) => setState(() {
                    if (v!) {
                      selected.add(order['id']);
                    } else {
                      selected.remove(order['id']);
                    }
                  }),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 14,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            order['room'],
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: colors.onSurface,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: colors.primaryContainer.withValues(
                                alpha: .65,
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.schedule,
                                  size: 15,
                                  color: colors.primary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '${order['slot'] ?? ''}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: colors.onPrimaryContainer,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '$qty items',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      GuestContact(order),
                    ],
                  ),
                ),
                if (comment.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Tooltip(
                      message: comment,
                      child: ActionChip(
                        label: const Text('Comment'),
                        labelStyle: TextStyle(
                          color: colors.error,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                        backgroundColor: colors.errorContainer,
                        side: BorderSide.none,
                        onPressed: () => setState(
                          () => expanded = open ? null : order['id'],
                        ),
                      ),
                    ),
                  ),
                IconButton.filledTonal(
                  tooltip: 'Edit order for ${order['room']}',
                  onPressed: () => edit(order),
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip:
                      '${open ? 'Collapse' : 'Expand'} order ${order['room']}',
                  onPressed: () =>
                      setState(() => expanded = open ? null : order['id']),
                  icon: Icon(open ? Icons.expand_less : Icons.expand_more),
                ),
              ],
            ),
          ),
          ExpressiveSize(
            child: open
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(48, 0, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Divider(height: 20),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'ORDER ITEMS',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: .8,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              Text(
                                'QTY',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        for (final line in orderedOrderLines(app.data, order))
                          Container(
                            margin: const EdgeInsets.only(bottom: 4),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: colors.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Wrap(
                                    spacing: 10,
                                    runSpacing: 6,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      CategoryBadge(
                                        findById(
                                              app.data['categories'],
                                              line['categoryId'],
                                            ) ??
                                            {
                                              'name': line['categoryName'],
                                              'color': line['categoryColor'],
                                            },
                                      ),
                                      Text(
                                        line['name'],
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  '${line['qty']}',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: colors.onSurface,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (comment.isNotEmpty)
                          Container(
                            margin: const EdgeInsets.only(top: 8),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: colors.errorContainer.withValues(
                                alpha: .4,
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: SelectableText(
                              comment,
                              style: TextStyle(
                                color: colors.error,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        if (order['mergedOrders'] is List)
                          originalOrders(order),
                        if (order['emailSource'] is Json &&
                            (order['emailSource']['html'] != null ||
                                order['emailSource']['text'] != null))
                          Align(
                            alignment: Alignment.centerRight,
                            child: ShowEmailButton(order['emailSource']),
                          ),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity, height: 0),
          ),
        ],
      ),
    );
  }

  Widget originalOrders(Json order) => Material(
    color: Colors.transparent,
    child: ExpansionTile(
      title: Text('Original orders (${rows(order['mergedOrders']).length})'),
      children: [
        for (final source in rows(order['mergedOrders']))
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${source['room']} · ${source['slot']}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                GuestContact(source),
                if (source['emailSource'] is Json)
                  ShowEmailButton(source['emailSource']),
                if (source['mergedOrders'] is List) originalOrders(source),
              ],
            ),
          ),
      ],
    ),
  );

  Future<void> dismissPending() async {
    final ids = Set<String>.of(pendingSelected);
    if (ids.isEmpty) return;
    if (!await confirm(
      context,
      'Dismiss ${ids.length} pending orders?',
      'The selected orders will be removed from Pending orders. Their emails stay untouched and can be reimported later.',
      action: 'Dismiss selected',
    )) {
      return;
    }
    if (!mounted) return;
    await run(() async {
      final count = app.email.dismissMany(ids);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$count pending orders dismissed.')),
        );
      }
    });
  }

  Future<void> acceptPending() async {
    final ids = pendingSelected.isEmpty
        ? app.email.queue.map((entry) => entry['id'] as String).toSet()
        : Set<String>.of(pendingSelected);
    await run(() async {
      final count = app.email.acceptReady(ids, cabinIds: Map.of(cabins));
      if (!mounted) return;
      final remaining = app.email.queue
          .where((entry) => ids.contains(entry['id']))
          .length;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$count orders accepted.${remaining > 0 ? ' $remaining still need review.' : ''}',
          ),
        ),
      );
    });
  }

  Widget pendingControls() {
    final queue = app.email.queue;
    final ready = queue
        .where(
          (entry) =>
              (pendingSelected.isEmpty ||
                  pendingSelected.contains(entry['id'])) &&
              app.email.bulkReady(entry, cabinId: cabins[entry['id']]),
        )
        .length;
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Checkbox(
              key: const ValueKey('select-all-pending'),
              semanticLabel: 'Select all pending orders',
              tristate: true,
              value: pendingSelected.isEmpty
                  ? false
                  : pendingSelected.length == queue.length
                  ? true
                  : null,
              onChanged: (_) => setState(() {
                if (pendingSelected.length == queue.length) {
                  pendingSelected.clear();
                } else {
                  pendingSelected.addAll(
                    queue.map((entry) => entry['id'] as String),
                  );
                }
              }),
            ),
            Text(
              'Pending orders · ${queue.length}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(width: 8),
            PopupMenuButton<String>(
              tooltip: 'Sort pending orders',
              icon: const Icon(Icons.sort),
              onSelected: (value) => run(() async {
                app.edit((data) {
                  if (value.startsWith('ready:')) {
                    data['pendingReadyPosition'] = value.substring(6);
                  } else {
                    data['pendingViewSort'] = value;
                  }
                });
              }),
              itemBuilder: (_) => [
                for (final option in orderSortOptions.entries)
                  CheckedPopupMenuItem(
                    value: option.key,
                    checked:
                        (app.data['pendingViewSort'] ?? 'oldest') == option.key,
                    child: Text(option.value),
                  ),
                const PopupMenuDivider(),
                for (final option in const {
                  'none': 'Ready orders: normal sorting',
                  'top': 'Ready orders at top',
                  'bottom': 'Ready orders at bottom',
                }.entries)
                  CheckedPopupMenuItem(
                    value: 'ready:${option.key}',
                    checked:
                        (app.data['pendingReadyPosition'] ?? 'none') ==
                        option.key,
                    child: Text(option.value),
                  ),
              ],
            ),
          ],
        ),
        FilledButton.tonalIcon(
          key: const ValueKey('accept-ready-pending'),
          onPressed: ready == 0 ? null : acceptPending,
          icon: const Icon(Icons.done_all),
          label: Text(
            pendingSelected.isEmpty
                ? 'Accept all ready ($ready)'
                : 'Accept selected ready ($ready)',
          ),
        ),
        OutlinedButton.icon(
          key: const ValueKey('dismiss-selected-pending'),
          onPressed: pendingSelected.isEmpty ? null : dismissPending,
          style: OutlinedButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          icon: const Icon(Icons.delete_outline),
          label: Text('Dismiss selected (${pendingSelected.length})'),
        ),
      ],
    );
  }

  Widget emailRow(Json entry) {
    final ids = app.email.matches(entry);
    final quick = app.email.quickReady(entry, matchedIds: ids);
    final safe = rows(app.data['safeCabins']);
    final chosen = safe.any((c) => c['id'] == cabins[entry['id']])
        ? cabins[entry['id']]
        : app.email.matchingCabin(entry);
    final open = expandedEmail == entry['id'];
    final colors = Theme.of(context).colorScheme;
    final comment = '${entry['comment'] ?? ''}';
    final qty = rows(entry['lines'])
        .fold<num>(0, (sum, l) => sum + (l['qty'] as num));
    final missing = ids.where((id) => id.isEmpty).length;
    final faults = <String>[
      if (chosen == null) 'Select cabin',
      if (!slots.contains(entry['slot'])) 'Delivery time',
      if (missing > 0) '$missing unmapped',
      if (ids.isEmpty) 'No items',
      if (entry['kind'] != 'breakfast') 'Check breakfast',
      if ((entry['warnings'] as List? ?? []).isNotEmpty) 'Source warning',
    ];
    void review() => showDialog(
      context: context,
      builder: (_) => EmailReview(app, entry, selectedCabin: chosen),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: pendingSelected.contains(entry['id'])
            ? colors.primaryContainer.withValues(alpha: .3)
            : colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: pendingSelected.contains(entry['id'])
              ? colors.primary
              : colors.outlineVariant,
        ),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
            child: Row(
              children: [
                Checkbox(
                  key: ValueKey('select-pending-${entry['id']}'),
                  semanticLabel:
                      'Select pending order for ${guestCabin(entry)}',
                  value: pendingSelected.contains(entry['id']),
                  onChanged: (value) => setState(() {
                    if (value == true) {
                      pendingSelected.add(entry['id']);
                    } else {
                      pendingSelected.remove(entry['id']);
                    }
                  }),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 14,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SizedBox(
                            width: 200,
                            child: DropdownButtonFormField<String>(
                              key: ValueKey('cabin-${entry['id']}-$chosen'),
                              initialValue: chosen,
                              isExpanded: true,
                              style: TextStyle(
                                fontFamily: 'Segoe UI',
                                color: chosen == null
                                    ? colors.error
                                    : colors.onSurface,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                              hint: Text(
                                guestCabin(entry).isEmpty
                                    ? 'Select cabin'
                                    : guestCabin(entry),
                                style: TextStyle(color: colors.error),
                              ),
                              selectedItemBuilder: (_) => safe
                                  .map(
                                    (c) => Text(
                                      cabins[entry['id']] == null
                                          ? guestCabin(entry)
                                          : c['name'],
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  )
                                  .toList(),
                              decoration: const InputDecoration(
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                              ),
                              items: safe
                                  .map(
                                    (c) => DropdownMenuItem(
                                      value: c['id'] as String,
                                      child: Text(
                                        c['name'],
                                        style: TextStyle(
                                          color: colors.onSurface,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) =>
                                  setState(() => cabins[entry['id']] = v!),
                            ),
                          ),
                          if ('${entry['slot'] ?? ''}'.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: colors.primaryContainer.withValues(
                                  alpha: .65,
                                ),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.schedule,
                                    size: 15,
                                    color: colors.primary,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '${entry['slot']}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: colors.onPrimaryContainer,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          Text(
                            '$qty items',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      GuestContact(
                        entry,
                        trailing: [
                          for (final fault in faults)
                            Tooltip(
                              message: fault == 'Source warning'
                                  ? (entry['warnings'] as List).join('\n')
                                  : fault,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.errorContainer,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  fault,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: colors.onErrorContainer,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                if (comment.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Tooltip(
                      message: comment,
                      child: ActionChip(
                        label: const Text('Comment'),
                        labelStyle: TextStyle(
                          color: colors.error,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                        backgroundColor: colors.errorContainer,
                        side: BorderSide.none,
                        onPressed: () => setState(
                          () => expandedEmail = open ? null : entry['id'],
                        ),
                      ),
                    ),
                  ),
                IconButton.filledTonal(
                  tooltip: quick ? 'Accept breakfast order' : 'Review & map',
                  onPressed: quick && chosen == null
                      ? null
                      : () {
                          if (quick) {
                            run(() async {
                              app.email.accept({
                                'id': entry['id'],
                                'safeCabinId': chosen,
                                'confirmed': true,
                                'mode': 'quick',
                              });
                            });
                          } else {
                            review();
                          }
                        },
                  icon: Icon(
                    quick ? Icons.check_circle_outline : Icons.edit_outlined,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip:
                      '${open ? 'Collapse' : 'Expand'} pending order ${entry['room']}',
                  onPressed: () =>
                      setState(() => expandedEmail = open ? null : entry['id']),
                  icon: Icon(open ? Icons.expand_less : Icons.expand_more),
                ),
              ],
            ),
          ),
          ExpressiveSize(
            child: open
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Divider(height: 20),
                        for (final warning in entry['warnings'] ?? [])
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              '$warning',
                              style: TextStyle(color: colors.error),
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'ORDER ITEMS',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: .8,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              Text(
                                'QTY',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        for (final sortedLine in orderedOrderLines(app.data, {
                          'lines': [
                            for (var index = 0; index < ids.length; index++)
                              <String, dynamic>{
                                ...entry['lines'][index],
                                'itemId': ids[index],
                                'sourceIndex': index,
                              },
                          ],
                        }))
                          Builder(
                            builder: (_) {
                              final i = sortedLine['sourceIndex'] as int;
                              final line = entry['lines'][i],
                                  item = findById(app.data['items'], ids[i]),
                                  category = findById(
                                    app.data['categories'],
                                    item?['categoryId'],
                                  );
                              return Container(
                                margin: const EdgeInsets.only(bottom: 4),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Wrap(
                                            spacing: 10,
                                            runSpacing: 6,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            children: [
                                              if (category != null)
                                                CategoryBadge(category)
                                              else
                                                Icon(
                                                  Icons.warning_amber,
                                                  color: colors.error,
                                                  size: 18,
                                                ),
                                              Text(
                                                '${item?['name'] ?? line['name']}',
                                                style: const TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (item == null)
                                            Text(
                                              'Needs mapping',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: colors.error,
                                              ),
                                            )
                                          else if (item['name'] != line['name'])
                                            Text(
                                              'Email: ${line['name']}',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: colors.onSurfaceVariant,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Text(
                                      '${line['qty']}',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: colors.onSurface,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        if (comment.isNotEmpty)
                          Container(
                            margin: const EdgeInsets.only(top: 8),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: colors.errorContainer.withValues(
                                alpha: .4,
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: SelectableText(
                              comment,
                              style: TextStyle(
                                color: colors.error,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        Wrap(
                          alignment: WrapAlignment.end,
                          spacing: 8,
                          children: [
                            ShowEmailButton(entry),
                            TextButton(
                              onPressed: review,
                              child: const Text('Full review'),
                            ),
                            TextButton(
                              onPressed: () async {
                                if (await confirm(
                                  context,
                                  'Dismiss pending order?',
                                  'The email stays untouched and will not be imported again.',
                                  action: 'Dismiss',
                                )) {
                                  run(() async {
                                    app.email.dismiss(entry['id']);
                                  });
                                }
                              },
                              child: const Text('Dismiss'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity, height: 0),
          ),
        ],
      ),
    );
  }
}
