// Copyright (c) 2026 ReLU Technologies Private Limited. All rights reserved.
import 'package:flutter/material.dart';

import '../../core/utilities/date_range.dart';

/// One selectable value in a filter: the API value and the text shown.
class FilterOption {
  const FilterOption(this.value, this.label);
  final String? value;
  final String label;
}

/// The filters of the mock-ups: site, device type, equipment and date range, with Refresh and Export. Options come
/// from the backend (never invented here); an unavailable list is simply not shown. The bar holds no data: it
/// reports changes and the screen decides what to load.
class FilterBar extends StatelessWidget {
  const FilterBar({
    super.key,
    this.sites,
    this.deviceTypes,
    this.equipment,
    this.site,
    this.deviceType,
    this.device,
    this.range,
    this.rangePresets = const [7, 30],
    this.onSite,
    this.onDeviceType,
    this.onDevice,
    this.onRange,
    this.onRefresh,
    this.onExport,
    this.exporting = false,
  });

  final List<FilterOption>? sites;
  final List<FilterOption>? deviceTypes;
  final List<FilterOption>? equipment;
  final String? site;
  final String? deviceType;
  final String? device;
  final DateRange? range;
  final List<int> rangePresets;
  final ValueChanged<String?>? onSite;
  final ValueChanged<String?>? onDeviceType;
  final ValueChanged<String?>? onDevice;
  final ValueChanged<DateRange>? onRange;
  final VoidCallback? onRefresh;
  final VoidCallback? onExport;
  final bool exporting;

  Widget _dropdown(String label, List<FilterOption> options, String? value, ValueChanged<String?>? onChanged, Key key) {
    return SizedBox(
      width: 200,
      child: DropdownButtonFormField<String?>(
        key: key,
        initialValue: options.any((o) => o.value == value) ? value : null,
        isExpanded: true,
        decoration: InputDecoration(labelText: label, isDense: true),
        items: [for (final o in options) DropdownMenuItem<String?>(value: o.value, child: Text(o.label, overflow: TextOverflow.ellipsis))],
        onChanged: onChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (sites != null) _dropdown('Site', sites!, site, onSite, const Key('filter-site')),
        if (deviceTypes != null) _dropdown('Device type', deviceTypes!, deviceType, onDeviceType, const Key('filter-device-type')),
        if (equipment != null) _dropdown('Equipment', equipment!, device, onDevice, const Key('filter-equipment')),
        if (onRange != null)
          SegmentedButton<int>(
            key: const Key('filter-range'),
            showSelectedIcon: false,
            segments: [for (final d in rangePresets) ButtonSegment(value: d, label: Text('Last $d days'))],
            selected: {
              if (range != null && rangePresets.contains(range!.length.inDays)) range!.length.inDays,
            },
            emptySelectionAllowed: true,
            onSelectionChanged: (s) {
              if (s.isNotEmpty) onRange!(DateRange.lastDays(s.first));
            },
          ),
        if (onRefresh != null) OutlinedButton.icon(key: const Key('filter-refresh'), onPressed: onRefresh, icon: const Icon(Icons.refresh), label: const Text('Refresh')),
        if (onExport != null)
          FilledButton.tonalIcon(
            key: const Key('filter-export'),
            onPressed: exporting ? null : onExport,
            icon: const Icon(Icons.download),
            label: Text(exporting ? 'Exporting...' : 'Export'),
          ),
      ],
    );
  }
}
