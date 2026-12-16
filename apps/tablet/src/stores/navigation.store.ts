import { create } from 'zustand'
import { navigation, type Navigation } from '@paddock/core'
import { config } from '../config'
import { ha } from '../ha'
import { TABS } from '../shell/tabs'

interface NavigationStore {
  /** The main screens chosen on a screen of the home, or null: paddock.yaml decides (navigation.main). */
  saved: string[] | null
  /** The integration keeps a choice (0.14.0 and later): the menu can be changed from here. */
  editable: boolean
  /** The ⋯ menu is open; `at`: where its right edge goes on the stage (px). */
  open: boolean
  at: number
  editing: boolean
}

export const useNavigation = create<NavigationStore>()(() => ({ saved: null, editable: false, open: false, at: 0, editing: false }))

let subscribed = false
ha.onStatus(async (status) => {
  if (status !== 'live' || subscribed) return
  subscribed = true
  try {
    // every screen of the home sees the same menu, and a change made on one at once
    await ha.subscribe<{ main: string[] | null }>({ type: 'paddock/navigation/subscribe' }, (view) => useNavigation.setState({ saved: view.main, editable: true }))
  } catch {
    // an integration older than 0.14.0: paddock.yaml alone
    subscribed = false
    useNavigation.setState({ editable: false })
  }
})

/** The menu of this home now. */
export function useMenu(): Navigation {
  const saved = useNavigation((s) => s.saved)
  return navigation(
    TABS.map((t) => t.id),
    config.navigation,
    saved,
  )
}

export const openMenu = (at: number) => useNavigation.setState({ open: true, at, editing: false })
export const closeMenu = () => useNavigation.setState({ open: false, editing: false })
export const editMenu = (editing: boolean) => useNavigation.setState({ editing })

/** New main screens for every screen of the home (null: back to paddock.yaml). Shown at once, kept by Home Assistant. */
export async function saveMenu(main: string[] | null) {
  const before = useNavigation.getState().saved
  useNavigation.setState({ saved: main })
  try {
    await ha.command({ type: 'paddock/navigation/save', main })
  } catch (error) {
    console.warn('[paddock] navigation', error)
    useNavigation.setState({ saved: before })
  }
}
