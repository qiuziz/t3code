import { connection } from '@kit.NetworkKit';
import { UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';

interface NetworkStateResult {
  type: string;
  isConnected: boolean;
  isInternetReachable: boolean;
}

class OriginalExpoNetworkModule extends UITurboModule {
  async getNetworkStateAsync(): Promise<NetworkStateResult> {
    try {
      const hasDefault: boolean = connection.hasDefaultNetSync();
      if (!hasDefault) {
        return { type: 'NONE', isConnected: false, isInternetReachable: false };
      }
      const handle: connection.NetHandle = connection.getDefaultNetSync();
      const caps: connection.NetCapabilities = connection.getNetCapabilitiesSync(handle);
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
      return {
        type,
        isConnected: true,
        isInternetReachable,
      };
    } catch (_err) {
      return { type: 'UNKNOWN', isConnected: false, isInternetReachable: false };
    }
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
    return false;
  }
}

export function createOriginalExpoNetworkModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalExpoNetworkModule(ctx);
}
