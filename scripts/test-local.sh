#!/bin/bash
set -euo pipefail
project_root="$(cd "$(dirname "$0")/.." && pwd)"
test_root="$(mktemp -d "${TMPDIR%/}/notch-unified-tests.XXXXXX")"
trap '/bin/rm -rf "$test_root"' EXIT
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

# Optical corroboration, false positives, debounce and lid/wake safety.
swiftc -parse-as-library "$project_root/boringNotch/IntegratedModules/PhysicalNotch/PhysicalTapDetector.swift" \
  "$project_root/Tests/PhysicalTapChecks.swift" -o "$test_root/physical-tap-checks"
"$test_root/physical-tap-checks"

# Public third-party integration schemas and child-process lifecycle.
integration_root="$project_root/boringNotch/IntegratedModules/Integrations"
swiftc -parse-as-library "$integration_root/IntegrationModels.swift" "$integration_root/IntegrationProcess.swift" \
  "$integration_root/IntegrationSettings.swift" "$integration_root/ProviderConnection.swift" "$integration_root/IntegrationServices.swift" "$integration_root/IntegrationManager.swift" \
  "$project_root/Tests/IntegrationChecks.swift" -o "$test_root/integration-checks"
"$test_root/integration-checks"

# Autonomous native routing and legacy Insomnia restoration, with a fake system.
swiftc -parse-as-library "$integration_root/IntegrationModels.swift" "$integration_root/IntegrationProcess.swift" \
  "$integration_root/InsomniaPowerService.swift" "$project_root/boringNotch/IntegratedModules/LidAwakeSession.swift" \
  "$project_root/Tests/InsomniaPowerChecks.swift" -o "$test_root/insomnia-power-checks"
"$test_root/insomnia-power-checks"

# Local agent event contracts and preservation of existing third-party hooks.
agent_root="$project_root/boringNotch/IntegratedModules/Agents"
swiftc -parse-as-library "$agent_root/AgentEvent.swift" "$agent_root/AgentHooks.swift" "$agent_root/FocusTimer.swift" \
  "$project_root/Tests/AgentChecks.swift" -o "$test_root/agent-checks"
"$test_root/agent-checks"
swiftc -O -parse-as-library "$agent_root/AgentEvent.swift" "$agent_root/AgentApplicationRegistry.swift" "$project_root/boringNotch/IntegratedModules/Agents/AgentLocalSocket.swift" "$project_root/boringNotch/IntegratedModules/Agents/AgentHookProjection.swift" "$project_root/Tools/NotchAgentBridge.swift" -o "$test_root/NotchAgentBridge"

# Native power engine with a fake system: no real sleep setting is changed here.
swiftc -parse-as-library "$project_root/Tools/PowerGuardCore.swift" "$project_root/Tests/LidAwakeChecks.swift" -o "$test_root/lid-awake-checks"
"$test_root/lid-awake-checks"
# Passive local Codex session observation, including actual FSEvents delivery and cancellation.
swiftc -parse-as-library "$agent_root/AgentEvent.swift" "$agent_root/CodexSessionObserver.swift" \
  "$project_root/Tests/CodexSessionChecks.swift" -o "$test_root/codex-session-checks"
# Successful/failed discussion openings and durable per-response acknowledgement.
swiftc -parse-as-library "$agent_root/AgentEvent.swift" "$agent_root/CodexSessionObserver.swift" \
  "$agent_root/AgentApplicationRegistry.swift" "$agent_root/AgentMonitor.swift" \
  "$project_root/Tests/AgentInboxChecks.swift" -o "$test_root/agent-inbox-checks"
"$test_root/agent-inbox-checks"
"$test_root/codex-session-checks"
# Successful/failed discussion openings and durable per-response acknowledgement.
swiftc -parse-as-library "$agent_root/AgentEvent.swift" "$agent_root/CodexSessionObserver.swift" \
  "$agent_root/AgentApplicationRegistry.swift" "$agent_root/AgentMonitor.swift" \
  "$project_root/Tests/AgentInboxChecks.swift" -o "$test_root/agent-inbox-checks"
"$test_root/agent-inbox-checks"
# Expand/collapse geometry across normal and small displays.
swiftc -parse-as-library "$project_root/boringNotch/IntegratedModules/NotchPresentationGeometry.swift" \
  "$project_root/Tests/NotchGeometryChecks.swift" -o "$test_root/notch-geometry-checks"
"$test_root/notch-geometry-checks"

# Independent time tools and local app/plugin registration; no real alarm or agent task started.
swiftc -parse-as-library "$agent_root/FocusTimer.swift" "$project_root/boringNotch/IntegratedModules/TimeTools.swift" \
  "$agent_root/AgentApplicationRegistry.swift" "$agent_root/AgentHooks.swift" "$agent_root/OpenCodeHooks.swift" \
  "$project_root/Tests/TimeToolsChecks.swift" -o "$test_root/time-tools-checks"
"$test_root/time-tools-checks"
if command -v node >/dev/null && [ -x /usr/bin/python3 ]; then
  swiftc -parse-as-library "$agent_root/AgentApplicationRegistry.swift" "$agent_root/AgentHooks.swift" "$agent_root/OpenCodeHooks.swift" \
    "$project_root/Tests/ExportOpenCodePlugin.swift" -o "$test_root/export-opencode-plugin"
  "$test_root/export-opencode-plugin" "$test_root/plugin.mjs"
  node "$project_root/Tests/OpenCodePluginChecks.mjs" "$test_root/plugin.mjs"
  "$test_root/export-opencode-plugin" "$test_root/plugin-v2.mjs" --v2
  node "$project_root/Tests/OpenCodeV2PluginChecks.mjs" "$test_root/plugin-v2.mjs"
fi

# Second-row geometry, including negative origins and vertically stacked displays.
swiftc -parse-as-library "$project_root/boringNotch/IntegratedModules/MenuBar/NUMenuLayout.swift" \
  "$project_root/Tests/MenuBarOrganizerChecks.swift" -o "$test_root/menu-bar-checks"
"$test_root/menu-bar-checks"

# Isolated pasteboard and preferences; never reads the user's clipboard.
swiftc -parse-as-library "$project_root/boringNotch/IntegratedModules/NotchPresentationGeometry.swift" \
  "$project_root/boringNotch/IntegratedModules/NotchActionStyle.swift" \
  "$project_root/boringNotch/IntegratedModules/Clipboard/ClipboardHistoryModuleView.swift" \
  "$project_root/Tests/ClipboardChecks.swift" -o "$test_root/clipboard-checks"
"$test_root/clipboard-checks"

# AI Agent Center: real Unix IPC, permission delivery, metadata privacy and reversible config plans.
swiftc -parse-as-library "$agent_root/AgentEvent.swift" "$agent_root/AgentSession.swift" \
  "$agent_root/AgentLocalSocket.swift" "$agent_root/AgentHookProjection.swift" \
  "$agent_root/AgentApplicationRegistry.swift" "$agent_root/AgentHooks.swift" "$agent_root/OpenCodeHooks.swift" \
  "$project_root/boringNotch/AIAgentsSecurity.swift" "$project_root/boringNotch/AIAgentsTransport.swift" \
  "$project_root/Tests/AIAgentsCenterChecks.swift" -o "$test_root/ai-agent-center-checks"
"$test_root/ai-agent-center-checks" "$test_root/NotchAgentBridge"
swiftc -parse-as-library "$agent_root/AgentEvent.swift" "$project_root/Tests/AIAgentStateChecks.swift" -o "$test_root/ai-agent-state-checks"
"$test_root/ai-agent-state-checks"
