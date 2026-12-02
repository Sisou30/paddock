import type { ComponentType } from 'react'
import { CinemaPage } from '../pages/CinemaPage'
import { AutomationsPage } from '../pages/AutomationsPage'
import { CamerasPage } from '../pages/CamerasPage'
import { CleaningPage } from '../pages/CleaningPage'
import { CoversPage } from '../pages/CoversPage'
import { EnergyPage } from '../pages/EnergyPage'
import { OutdoorPage } from '../pages/OutdoorPage'
import { HeatingPage } from '../pages/HeatingPage'
import { HomePage } from '../pages/HomePage'
import { LightsPage } from '../pages/LightsPage'
import { GamingPage } from '../pages/GamingPage'
import { MusicPage } from '../pages/MusicPage'
import type { ViewId } from '../stores/ui.store'

/** The screen of each tab; both layouts (tablet and phone) show the same ones. */
export const PAGES: Partial<Record<ViewId, ComponentType>> = {
  home: HomePage,
  lights: LightsPage,
  covers: CoversPage,
  heating: HeatingPage,
  cinema: CinemaPage,
  gaming: GamingPage,
  music: MusicPage,
  energy: EnergyPage,
  outdoor: OutdoorPage,
  cleaning: CleaningPage,
  cameras: CamerasPage,
  automations: AutomationsPage,
}
