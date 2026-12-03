// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Front Porch AI is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with Front Porch AI. If not, see <https://www.gnu.org/licenses/>.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:front_porch_ai/models/hardware_info.dart';

import 'gpu_names.dart';
import 'nvidia_smi.dart';

Future<HardwareInfo> detectWindowsHardware({required bool hasCuda, required bool hasRocm}) async {
  String gpuName = 'Unknown GPU';
  int vramMb = 0;
  var cardCount = 1;
  int? smallestCardMb;
  String vendor = 'Unknown';

  try {
    final smiResult = await runNvidiaSmi(['--query-gpu=name,memory.total', '--format=csv,noheader,nounits']);
    if (smiResult != null) {
      final parsed = parseNvidiaSmi(smiResult.stdout.toString());
      if (parsed.name.isNotEmpty && parsed.name != 'Unknown GPU') {
        gpuName = parsed.name;
      }
      if (parsed.vramMb > 0) vramMb = parsed.vramMb;
      if (parsed.cards > 0) cardCount = parsed.cards;
      smallestCardMb = parsed.smallestMb;
      debugPrint('[Hardware] nvidia-smi (Method 0): $gpuName, ${vramMb}MB');
    }

    if (gpuName == 'Unknown GPU' || vramMb == 0) {
      final regResult = await Process.run('powershell', [
        '-command',
        r"Get-ItemProperty 'HKLM:\SYSTEM\ControlSet001\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\*' -ErrorAction SilentlyContinue | Select-Object DriverDesc, 'HardwareInformation.qwMemorySize' | ConvertTo-Json",
      ]);

      if (regResult.stdout.toString().trim().isNotEmpty) {
        try {
          var json = jsonDecode(regResult.stdout.toString());
          if (json is! List) json = [json];

          var bestGpu = json[0];
          var namedGpu = json[0];
          bool namedGpuSet = false;
          int maxVram = 0;

          for (var item in json) {
            var memSize = item['HardwareInformation.qwMemorySize'];
            int size = 0;
            if (memSize is int) {
              size = memSize;
            } else if (memSize is double) {
              size = memSize.round();
            } else if (memSize is String) {
              size = int.tryParse(memSize) ?? double.tryParse(memSize)?.round() ?? 0;
            }

            if (size > maxVram) {
              maxVram = size;
              bestGpu = item;
            }

            final desc = item['DriverDesc'];
            if (!namedGpuSet && desc is String && desc.trim().isNotEmpty) {
              namedGpu = item;
              namedGpuSet = true;
            }
          }

          if (maxVram > 0) {
            if (vramMb == 0) {
              vramMb = (maxVram / (1024 * 1024)).round();
            }
            final desc = bestGpu['DriverDesc'];
            if (gpuName == 'Unknown GPU' && desc is String && desc.trim().isNotEmpty) {
              gpuName = desc;
            }
          } else if (namedGpuSet && gpuName == 'Unknown GPU') {
            final desc = namedGpu['DriverDesc'];
            if (desc is String && desc.trim().isNotEmpty) {
              gpuName = desc;
            }
          }
          debugPrint('[Hardware] registry (Method 1): $gpuName, ${vramMb}MB');
        } catch (e) {
          print('Registry VRAM parse error: $e');
        }
      }
    }

    if (gpuName == 'Unknown GPU' || vramMb == 0) {
      final gpuResult = await Process.run('powershell', [
        '-command',
        'Get-CimInstance Win32_VideoController | Select-Object Name, AdapterRAM, AdapterCompatibility | ConvertTo-Json',
      ]);

      if (gpuResult.exitCode == 0) {
        final output = gpuResult.stdout.toString().trim();
        if (output.isNotEmpty) {
          var json = jsonDecode(output);
          if (json is! List) json = [json];

          var topGpu = json[0];
          bool foundDiscrete = false;
          for (var item in json) {
            final name = (item['Name'] ?? '').toString();
            final v = vendorFromGpuName(name);
            if (v == 'Nvidia' || v == 'AMD') {
              topGpu = item;
              foundDiscrete = true;
              break;
            }
          }
          if (!foundDiscrete) {
            int maxRam = 0;
            for (var item in json) {
              final raw = item['AdapterRAM'];
              final int ram = raw is int ? raw : (raw is String ? int.tryParse(raw) ?? 0 : 0);
              if (ram > maxRam) {
                maxRam = ram;
                topGpu = item;
              }
            }
          }
          if (gpuName == 'Unknown GPU') {
            final name = topGpu['Name'];
            if (name is String && name.trim().isNotEmpty) {
              gpuName = name;
            }
          }
          final adapterRam = topGpu['AdapterRAM'];
          final int adapterRamInt = adapterRam is int
              ? adapterRam
              : (adapterRam is String ? int.tryParse(adapterRam) ?? 0 : 0);
          if (adapterRamInt > 0 && vramMb == 0) {
            vramMb = (adapterRamInt / (1024 * 1024)).round();
          }
          debugPrint('[Hardware] WMI (Method 2): $gpuName, ${vramMb}MB');
        }
      }
    }

    vendor = vendorFromGpuName(gpuName);

    if (vramMb == 0 || gpuName == 'Unknown GPU' || vendor == 'Unknown') {
      final smiResult = await runNvidiaSmi(['--query-gpu=name,memory.total', '--format=csv,noheader,nounits']);
      if (smiResult != null) {
        final parsed = parseNvidiaSmi(smiResult.stdout.toString());
        if (gpuName == 'Unknown GPU' && parsed.name.isNotEmpty && parsed.name != 'Unknown GPU') {
          gpuName = parsed.name;
        }
        if (vramMb == 0 && parsed.vramMb > 0) vramMb = parsed.vramMb;
        if (parsed.cards > 0) cardCount = parsed.cards;
        smallestCardMb = parsed.smallestMb;
        debugPrint('[Hardware] nvidia-smi (Method 3): $gpuName, ${vramMb}MB');
      }
    }

    vendor = vendorFromGpuName(gpuName);
  } catch (e) {
    print('Windows GPU detection failed: $e');
  }

  final ramResult = await Process.run('powershell', [
    '-command',
    'Get-CimInstance Win32_ComputerSystem | Select-Object TotalPhysicalMemory | ConvertTo-Json',
  ]);

  int ramMb = 0;
  if (ramResult.exitCode == 0) {
    try {
      final json = jsonDecode(ramResult.stdout.toString());
      ramMb = ((json['TotalPhysicalMemory'] ?? 0) / (1024 * 1024)).round();
    } catch (e) {
      print('Error parsing RAM info: $e');
    }
  }

  bool isSharedMemory = false;
  try {
    final sharedResult = await Process.run('powershell', [
      '-command',
      'Get-CimInstance Win32_VideoController | Select-Object Name, AdapterRAM, SharedSystemMemory | ConvertTo-Json',
    ]);
    if (sharedResult.exitCode == 0) {
      final output = sharedResult.stdout.toString().trim();
      if (output.isNotEmpty) {
        var json = jsonDecode(output);
        if (json is! List) json = [json];

        int toInt(dynamic v) {
          if (v is int) return v;
          if (v is String) return int.tryParse(v) ?? 0;
          if (v is double) return v.round();
          return 0;
        }

        Map<String, dynamic>? matched;
        Map<String, dynamic>? mostShared;
        int mostSharedMb = -1;

        for (final item in json) {
          if (item is! Map<String, dynamic>) continue;
          final name = (item['Name'] ?? '').toString();
          if (matched == null && gpuNamesMatch(name, gpuName)) {
            matched = item;
            continue;
          }
          final sharedMb = (toInt(item['SharedSystemMemory']) / (1024 * 1024)).round();
          if (sharedMb > mostSharedMb) {
            mostSharedMb = sharedMb;
            mostShared = item;
          }
        }

        final canFallBack = vramMb == 0 || gpuName == 'Unknown GPU';
        final chosen = matched ?? (canFallBack ? mostShared : null);

        if (chosen != null) {
          final sharedMb = (toInt(chosen['SharedSystemMemory']) / (1024 * 1024)).round();
          final dedicatedMb = (toInt(chosen['AdapterRAM']) / (1024 * 1024)).round();
          if (sharedMb > dedicatedMb && sharedMb > 1024) {
            isSharedMemory = true;
            vramMb = dedicatedMb + sharedMb;
          }
          debugPrint(
            '[Hardware] shared-memory adapter: ${chosen['Name']} '
            '(matched: ${matched != null}, shared: ${sharedMb}MB, '
            'dedicated: ${dedicatedMb}MB) -> vram ${vramMb}MB, '
            'isShared $isSharedMemory',
          );
        }
      }
    }
  } catch (e) {
    print('Shared memory detection error: $e');
  }

  return HardwareInfo(
    gpuName: gpuName,
    vramMb: vramMb,
    ramMb: ramMb,
    vendor: vendor,
    hasCuda: hasCuda,
    hasRocm: hasRocm,
    hasMetal: false,
    isSharedMemory: isSharedMemory,
    cardCount: cardCount,
    smallestCardMb: smallestCardMb,
  );
}
