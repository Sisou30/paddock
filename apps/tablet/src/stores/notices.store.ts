import { create } from 'zustand'
import { ha } from '../ha'

/** What the integration can tell the phones besides the alarm (paddock.yaml says which ones this home has). */
export type NoticeKind = 'doorbell' | 'person' | 'gate' | 'battery'
export const NOTICE_KINDS: NoticeKind[] = ['doorbell', 'person', 'gate', 'battery']

export interface NoticesSettings {
  phones: string[]
  kinds: NoticeKind[]
}

export interface Notices {
  settings: NoticesSettings
  /** the kinds this home can tell */
  kinds: NoticeKind[]
  /** the phones that can be told: iPhones of the Paddock app, phones of the Home Assistant app */
  notifiers: { service: string; name: string }[]
}

interface NoticesStore {
  open: boolean
  notices: Notices | null
  /** unsupported: the Paddock integration is older than 0.13.0 */
  status: 'loading' | 'ready' | 'unsupported'
}

export const useNotices = create<NoticesStore>()(() => ({ open: false, notices: null, status: 'loading' }))

/** Opens the settings, read again each time (a phone may have registered since). */
export async function openNotices() {
  useNotices.setState({ open: true, status: 'loading' })
  try {
    const notices = await ha.command<Notices>({ type: 'paddock/notices/get' })
    useNotices.setState({ notices, status: 'ready' })
  } catch {
    useNotices.setState({ status: 'unsupported' })
  }
}

export const closeNotices = () => useNotices.setState({ open: false })

/** null, or the reason Home Assistant refused. */
async function ask(message: Record<string, unknown>): Promise<string | null> {
  try {
    await ha.command(message)
    return null
  } catch (error) {
    return (error as { message?: string }).message || 'unknown'
  }
}

export const saveNotices = (settings: NoticesSettings) => ask({ type: 'paddock/notices/save', settings })
export const testNotices = (phones: string[]) => ask({ type: 'paddock/notices/test', phones })

/** A chip pressed: in, or out. */
export const toggled = <T,>(list: T[], item: T): T[] => (list.includes(item) ? list.filter((x) => x !== item) : [...list, item])
