#!/bin/bash
set -euo pipefail
project_root="$(cd "$(dirname "$0")/.." && pwd)"
test_root="$(mktemp -d "${TMPDIR%/}/notch-unified-tests.XXXXXX")"
swift test --build-system native --package-path "$project_root/Modules/Teleprompter" --scratch-path "$test_root/Teleprompter"
swift test --build-system native --package-path "$project_root/Modules/WhatCable" --scratch-path "$test_root/WhatCable" \
  --filter 'PDVDOTests|ChargingDiagnosticTests|PowerSourceSynthesisTests|USB3SpeedCorroborationSelectorTests|CanonicalJoinKeyTests|BatteryChargeStateTests|CableClassificationTests|JSONFormatterTests|EDID.*Tests|CableSnapshotContextTests|LiveSnapshotTests'
swiftc -parse-as-library "$project_root/boringNotch/IntegratedModules/AwakeSession.swift" \
  "$project_root/Tests/AwakeSessionChecks.swift" -o "$test_root/awake-checks"
"$test_root/awake-checks"

metrics_root="$project_root/boringNotch/IntegratedModules/SystemMetrics"
swiftc -parse-as-library -O "$metrics_root/MetricsSMC.swift" "$metrics_root/MetricsFrequency.swift" \
  "$metrics_root/MetricsSensorCatalog.swift" "$metrics_root/MetricsStorage.swift" "$metrics_root/MetricsReader.swift" "$metrics_root/MetricsMonitor.swift" \
  "$project_root/Tests/SystemMetricsChecks.swift" -o "$test_root/metrics-checks"
"$test_root/metrics-checks"

# Battery estimates, including unavailable and paused charging states.
swiftc -parse-as-library "$project_root/boringNotch/IntegratedModules/BatteryTimeEstimate.swift" \
  "$project_root/Tests/BatteryEstimateChecks.swift" -o "$test_root/battery-checks"
"$test_root/battery-checks"
