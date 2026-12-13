import { ChannelError, GPUIMessenger } from './gpui/GPUIMessenger'
import { ChannelValue } from './gpui/GPUICodec'

export function registerServices(bus: GPUIMessenger): void {
  bus.setBinaryHandler('echo', async (data: Uint8Array): Promise<Uint8Array> => data)
  bus.setMethodHandler('bench', async (method: string, value: ChannelValue): Promise<ChannelValue> => {
    if (method !== 'echo') throw new ChannelError('not_implemented', method)
    return value
  })
}
