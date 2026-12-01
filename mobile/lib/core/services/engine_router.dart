import 'package:convertly_mobile/core/config/app_config.dart';
import 'package:convertly_mobile/core/services/conversion_engine.dart';
import 'package:convertly_mobile/core/services/formats_service.dart';
import 'package:convertly_mobile/core/services/local_engine.dart';
import 'package:convertly_mobile/core/services/remote_engine.dart';
import 'package:convertly_mobile/domain/models/tool_execution_class.dart';

/// Routes each conversion to either [LocalEngine] or [RemoteEngine] based on
/// its [ToolExecutionClass].
///
/// Class A (`local`) tools always use [LocalEngine], even when online, so
/// on-device capable files are never uploaded.
class EngineRouter {
  EngineRouter({
    required LocalEngine localEngine,
    required RemoteEngine remoteEngine,
    required FormatsService formatsService,
    this.classCPolicy = ClassCPolicy.preferLocal,
  }) : _localEngine = localEngine,
       _remoteEngine = remoteEngine,
       _formatsService = formatsService;

  final LocalEngine _localEngine;
  final RemoteEngine _remoteEngine;
  final FormatsService _formatsService;
  final ClassCPolicy classCPolicy;

  LocalEngine get localEngine => _localEngine;
  RemoteEngine get remoteEngine => _remoteEngine;

  ToolExecutionClass executionClassFor(
    String sourceFormat,
    String targetFormat, {
    String? action,
  }) {
    return LocalCapabilitiesCatalog.executionClassFor(
      sourceFormat,
      targetFormat,
      action: action,
    );
  }

  /// Selects the engine for `(sourceFormat -> targetFormat)` and optional [action].
  /// Returns `null` if neither engine supports the conversion.
  ConversionEngine? route(
    String sourceFormat,
    String targetFormat, {
    String? action,
  }) {
    if (!AppConfig.serverToolsEnabled) {
      return _localEngine.hasHandler(
            sourceFormat,
            targetFormat,
            action: action,
          )
          ? _localEngine
          : null;
    }

    final execClass = executionClassFor(
      sourceFormat,
      targetFormat,
      action: action,
    );

    switch (execClass) {
      case ToolExecutionClass.local:
        // Class A: always local when handler is registered (never upload).
        if (_localEngine.hasHandler(
          sourceFormat,
          targetFormat,
          action: action,
        )) {
          return _localEngine;
        }
        // Fallback to remote only until Step 4 registers local handlers.
        return _remoteEngine.supports(
              sourceFormat,
              targetFormat,
              action: action,
            )
            ? _remoteEngine
            : _localEngine;
      case ToolExecutionClass.serverOnly:
        return _remoteEngine.supports(
              sourceFormat,
              targetFormat,
              action: action,
            )
            ? _remoteEngine
            : null;
      case ToolExecutionClass.localWithCaveat:
        return switch (classCPolicy) {
          ClassCPolicy.preferLocal || ClassCPolicy.localWithServerRetry =>
            _localEngine.hasHandler(
                  sourceFormat,
                  targetFormat,
                  action: action,
                )
                ? _localEngine
                : (_remoteEngine.supports(
                        sourceFormat,
                        targetFormat,
                        action: action,
                      )
                      ? _remoteEngine
                      : _localEngine),
          ClassCPolicy.preferServer =>
            _remoteEngine.supports(
                  sourceFormat,
                  targetFormat,
                  action: action,
                )
                ? _remoteEngine
                : null,
        };
    }
  }

  bool isSupportedByAnyEngine(
    String sourceFormat,
    String targetFormat, {
    String? action,
  }) {
    if (!AppConfig.serverToolsEnabled) {
      return _localEngine.hasHandler(
        sourceFormat,
        targetFormat,
        action: action,
      );
    }
    return _localEngine.supports(sourceFormat, targetFormat, action: action) ||
        _formatsService.isSupported(sourceFormat, targetFormat);
  }
}
