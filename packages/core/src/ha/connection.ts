import {
  createConnection,
  createLongLivedTokenAuth,
  subscribeEntityStates,
  ERR_INVALID_AUTH,
  type Connection,
} from 'home-assistant-js-websocket'
import type { ConnectionStatus, HassEntities, ServiceCall } from './types'

export interface Credentials {
  url: string
  token: string
}

type Listener<T> = (value: T) => void

/**
 * The only object that talks to Home Assistant.
 * Framework-agnostic: the app subscribes to it and copies what it needs into its stores.
 */
export class HomeAssistant {
  status: ConnectionStatus = 'connecting'
  entities: HassEntities = {}

  private connection: Connection | null = null
  private waiting: Array<(c: Connection) => void> = []
  private entityListeners = new Set<Listener<HassEntities>>()
  private statusListeners = new Set<Listener<ConnectionStatus>>()

  /** Connects and keeps entities in sync. Rejects with 'invalid-auth' or 'unreachable'. */
  async connect({ url, token }: Credentials): Promise<void> {
    this.setStatus('connecting')
    try {
      const conn = await createConnection({ auth: createLongLivedTokenAuth(url.replace(/\/$/, ''), token) })
      this.connection = conn
      this.waiting.splice(0).forEach((resolve) => resolve(conn))
      this.setStatus('live')
      conn.addEventListener('ready', () => this.setStatus('live'))
      conn.addEventListener('disconnected', () => this.setStatus('reconnecting'))
      conn.addEventListener('reconnect-error', () => this.setStatus('error'))
      subscribeEntityStates(conn, (entities) => {
        this.entities = entities as HassEntities
        this.entityListeners.forEach((listener) => listener(this.entities))
      })
    } catch (error) {
      this.setStatus('error')
      throw new Error(error === ERR_INVALID_AUTH ? 'invalid-auth' : 'unreachable')
    }
  }

  /** Leaves Home Assistant and forgets what was read; `connect` may be called again. */
  close() {
    this.connection?.close()
    this.connection = null
    this.entities = {}
    this.setStatus('connecting')
  }

  /** Sends a service call. Failures are logged, never thrown at the UI. Resolves to false on failure. */
  async call({ domain, service, target, data }: ServiceCall): Promise<boolean> {
    try {
      const conn = await this.ready()
      await conn.sendMessagePromise({
        type: 'call_service',
        domain,
        service,
        service_data: { entity_id: target, ...data },
      })
      return true
    } catch (error) {
      console.warn(`[paddock] ${domain}.${service} failed`, error)
      return false
    }
  }

  /** Raw websocket command (calendars, statistics, forecasts…). */
  async command<T = unknown>(message: Record<string, unknown>): Promise<T> {
    const conn = await this.ready()
    return conn.sendMessagePromise<T>(message as any)
  }

  /** `resubscribe: false` for a caller that subscribes again by itself each time the line returns. */
  async subscribe<T = unknown>(message: Record<string, unknown>, callback: (data: T) => void, options?: { resubscribe?: boolean }): Promise<() => void> {
    const conn = await this.ready()
    return conn.subscribeMessage<T>(callback, message as any, options)
  }

  /** A home that loses its power or its internet closes nothing: asks, and drops a line that does not answer. */
  async checkAlive(timeoutMs = 10000) {
    const conn = this.connection
    if (!conn || this.status !== 'live') return
    let timer: ReturnType<typeof setTimeout> | undefined
    try {
      await Promise.race([conn.ping(), new Promise((_, reject) => (timer = setTimeout(reject, timeoutMs)))])
    } catch {
      conn.reconnect(true)
    } finally {
      clearTimeout(timer)
    }
  }

  onEntities(listener: Listener<HassEntities>): () => void {
    this.entityListeners.add(listener)
    if (Object.keys(this.entities).length) listener(this.entities)
    return () => this.entityListeners.delete(listener)
  }

  onStatus(listener: Listener<ConnectionStatus>): () => void {
    this.statusListeners.add(listener)
    listener(this.status)
    return () => this.statusListeners.delete(listener)
  }

  private ready(): Promise<Connection> {
    return this.connection ? Promise.resolve(this.connection) : new Promise((resolve) => this.waiting.push(resolve))
  }

  private setStatus(status: ConnectionStatus) {
    this.status = status
    this.statusListeners.forEach((listener) => listener(status))
  }
}
