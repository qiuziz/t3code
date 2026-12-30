import { connection } from '@kit.NetworkKit';
import settings from '@ohos.settings';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';

interface NetworkStateResult {
  type: string;
  isConnected: boolean;
  isInternetReachable: boolean;
}

function disconnectedState(): NetworkStateResult {
  return { type: 'NONE', isConnected: false, isInternetReachable: false };
}

function stateFromCapabilities(caps: connection.NetCapabilities): NetworkStateResult {
  const bearers: Array<connection.NetBearType> = caps.bearerTypes ?? [];
  const netCaps: Array<connection.NetCap> = caps.networkCap ?? [];
  let type: string = 'UNKNOWN';
  if (bearers.includes(connection.NetBearType.BEARER_WIFI)) {
    type = 'WIFI';
  } else if (bearers.includes(connection.NetBearType.BEARER_CELLULAR)) {
    type = 'CELLULAR';
  } else if (bearers.includes(connection.NetBearType.BEARER_ETHERNET)) {
    type = 'ETHERNET';
  } else if (bearers.includes(connection.NetBearType.BEARER_VPN)) {
    type = 'VPN';
  } else if (bearers.includes(connection.NetBearType.BEARER_BLUETOOTH)) {
    type = 'BLUETOOTH';
  }
  const isInternetReachable: boolean = netCaps.includes(connection.NetCap.NET_CAPABILITY_VALIDATED) ||
    netCaps.includes(connection.NetCap.NET_CAPABILITY_INTERNET);
  return { type, isConnected: true, isInternetReachable };
}

function currentNetworkState(): NetworkStateResult {
  try {
    if (!connection.hasDefaultNetSync()) {
      return disconnectedState();
    }
    const handle: connection.NetHandle = connection.getDefaultNetSync();
    return stateFromCapabilities(connection.getNetCapabilitiesSync(handle));
  } catch (_err) {
    return { type: 'UNKNOWN', isConnected: false, isInternetReachable: false };
  }
}

class OriginalExpoNetworkModule extends UITurboModule {
  private monitor: connection.NetConnection | null = null;
  private lastEmitted: string = '';

  // expo-network iOS NetworkModule.swift starts NWPathMonitor on the first listener and stops it
  // when the last listener is removed.
  startObservingNetworkState(): void {
    if (this.monitor !== null) {
      return;
    }
    try {
      const monitor: connection.NetConnection = connection.createNetConnection();
      monitor.on('netAvailable', (handle: connection.NetHandle): void => {
        if (this.monitor !== monitor) return;
        let state: NetworkStateResult;
        try {
          state = stateFromCapabilities(connection.getNetCapabilitiesSync(handle));
        } catch (_err) {
          state = { type: 'UNKNOWN', isConnected: true, isInternetReachable: false };
        }
        this.emitState('netAvailable', state);
      });
      monitor.on('netLost', (_handle: connection.NetHandle): void => {
        if (this.monitor !== monitor) return;
        this.emitState('netLost', disconnectedState());
      });
      monitor.on('netCapabilitiesChange', (info: connection.NetCapabilityInfo): void => {
        if (this.monitor !== monitor) return;
        this.emitState('netCapabilitiesChange', stateFromCapabilities(info.netCap));
      });
      this.monitor = monitor;
      this.lastEmitted = '';
      monitor.register((err: BusinessError): void => {
        if (err) {
          hilog.warn(0x0000, 'T3Network', 'register network listener failed code=%{public}d', err.code);
          if (this.monitor === monitor) {
            this.monitor = null;
          }
        }
      });
    } catch (_err) {
      this.monitor = null;
      hilog.warn(0x0000, 'T3Network', 'unable to start network monitoring');
    }
  }

  stopObservingNetworkState(): void {
    const monitor: connection.NetConnection | null = this.monitor;
    this.monitor = null;
    this.lastEmitted = '';
    if (monitor !== null) {
      try {
        monitor.unregister((_err: BusinessError): void => {});
      } catch (_err) {}
    }
  }

  __onDestroy__(): void {
    this.stopObservingNetworkState();
  }

  private emitState(reason: string, state: NetworkStateResult): void {
    const signature: string = state.type + ':' + String(state.isConnected) + ':' + String(state.isInternetReachable);
    if (signature === this.lastEmitted) {
      return;
    }
    this.lastEmitted = signature;
    try {
      this.ctx.rnInstance.emitDeviceEvent('ExpoNetwork::onNetworkStateChanged', state);
      hilog.info(0x0000, 'T3Network', '%{public}s type=%{public}s connected=%{public}s reachable=%{public}s',
        reason, state.type, String(state.isConnected), String(state.isInternetReachable));
    } catch (_err) {}
  }

  async getNetworkStateAsync(): Promise<NetworkStateResult> {
    return currentNetworkState();
  }

  async getIpAddressAsync(): Promise<string> {
    try {
      const handle: connection.NetHandle = connection.getDefaultNetSync();
      const props: connection.ConnectionProperties = connection.getConnectionPropertiesSync(handle);
      const addrs: Array<connection.LinkAddress> = props.linkAddresses ?? [];
      for (let i = 0; i < addrs.length; i++) {
        const ip: string = addrs[i].address?.address ?? '';
        if (ip.length > 0 && ip.includes('.') && !ip.startsWith('127.')) {
          return ip;
        }
      }
      return '0.0.0.0';
    } catch (_err) {
      return '0.0.0.0';
    }
  }

  async isAirplaneModeEnabledAsync(): Promise<boolean> {
    // expo-network iOS reads the airplane-mode setting. Harmony exposes the same flag as
    // settings.general.AIRPLANE_MODE_STATUS ("1" enabled, "0" disabled).
    try {
      const context = this.ctx.uiAbilityContext;
      const value: string = settings.getValueSync(context, settings.general.AIRPLANE_MODE_STATUS, '0');
      return value === '1';
    } catch (err) {
      hilog.warn(0x0000, 'T3Network', 'isAirplaneModeEnabledAsync failed: %{public}s', String(err));
      return false;
    }
  }
}

export function createOriginalExpoNetworkModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalExpoNetworkModule(ctx);
}
