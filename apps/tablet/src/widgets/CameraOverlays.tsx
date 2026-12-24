import { useEffect, useRef } from 'react'
import { CameraViewer } from '@paddock/ui'
import {
  cameraActionCall,
  doorbellShowing,
  loadCredentials,
  prettyFolder,
  snapshotUrl,
  toCamera,
  toCameraAction,
  type CameraConfig,
  type CameraEvent,
  type HassEntities,
  type HomeAssistant,
} from '@paddock/core'
import { config } from '../config'
import { ha } from '../ha'
import { formatTime, formatWeekday, t } from '../i18n'
import type { MessageKey } from '../i18n'
import { playRecording, startCameraStream, type CameraStream } from '../live/camera-stream'
import { useClock } from '../stores/clock.store'
import { cameras, useCameraList, useCameras } from '../stores/cameras.store'
import { useHass } from '../stores/hass.store'
import { homes, otherHa, useOtherHome } from '../stores/otherhome.store'

const kindKey = (k: string) => `events.kind.${k}` as MessageKey

/** "Salon · Personne" */
export function eventTitle(e: CameraEvent): string {
  // An "event" from the doorbell folder is a ring
  const kind = e.kind === 'event' && /^Sonnette/.test(e.dir) ? 'ring' : e.kind
  const label = t(kindKey(kind))
  return `${prettyFolder(e.dir)} · ${label === kindKey(kind) ? t('events.kind.event') : label}`
}

/** "Aujourd'hui · 11:05", "Hier · 18:20", "Mer. 18 · 09:12" */
export function eventWhen(time: number, now: number): string {
  const today = new Date(now)
  today.setHours(0, 0, 0, 0)
  const d = new Date(time)
  const day = Math.floor((d.getTime() - today.getTime()) / 864e5)
  const label = day >= 0 ? t('events.today') : day === -1 ? t('events.yesterday') : `${formatWeekday(d)} ${d.getDate()}`
  return `${label} · ${formatTime(d)}`
}

interface LiveProps {
  entity: string
  camera: CameraConfig | undefined
  /** Where the camera is: its address, connection and states */
  home: { url: string; ha: HomeAssistant; entities: HassEntities; hls: boolean; place?: string }
  ringAt: number
  onClose: () => void
}

function LiveViewer({ entity, camera: cfg, home, ringAt, onClose }: LiveProps) {
  const { playing, mode, error, muted } = useCameras()
  const now = useClock((s) => s.now)
  const host = useRef<HTMLDivElement>(null)
  const stream = useRef<CameraStream | null>(null)

  useEffect(() => {
    if (!host.current) return
    const callbacks = {
      onPlaying: (m: 'rtc' | 'hls') => useCameras.setState({ playing: true, mode: m }),
      onError: () => useCameras.setState({ error: true }),
      onMuted: (m: boolean) => useCameras.setState({ muted: m }),
    }
    stream.current = startCameraStream(entity, host.current, callbacks, { ha: home.ha, hls: home.hls })
    return () => stream.current?.stop()
  }, [entity])

  const camera = cfg && toCamera(cfg, home.entities[entity])
  const actions = (cfg?.actions ?? []).map((cfg) => {
    const state = toCameraAction(cfg, home.entities[cfg.entity])
    return {
      id: cfg.entity,
      label: cfg.name,
      icon: cfg.icon,
      active: state.active,
      disabled: !state.available || state.moving,
      onPress: () => {
        const call = cameraActionCall(cfg, state)
        if (call) home.ha.call(call)
      },
    }
  })

  // a visit is only ever opened by a ring, so the camera shown is that home's doorbell
  const ringing = doorbellShowing(entity, home.place ? entity : config.cameras?.doorbell?.camera, ringAt, now)
  const status = (ringing ? t('cameras.ringing') : '') + (playing ? t(mode === 'hls' ? 'cameras.liveDelayed' : 'cameras.liveNow') : error ? t('cameras.snapshots') : t('cameras.connecting'))
  return (
    <CameraViewer
      place={home.place}
      title={camera?.name ?? ''}
      status={status}
      dot={playing ? 'var(--pd-coral)' : 'var(--pd-text-3)'}
      snapshot={camera?.picture ? snapshotUrl(home.url, camera.picture, playing ? 0 : Math.floor(now / 2000)) : ''}
      hostRef={host}
      actions={actions}
      sound={{
        on: !muted,
        label: muted ? t('cameras.soundOff') : t('cameras.sound'),
        onToggle: () => {
          const on = muted
          stream.current?.setSound(on)
          useCameras.setState({ muted: !on })
        },
      }}
      onClose={onClose}
    />
  )
}

function HomeViewer({ entity }: { entity: string }) {
  const entities = useHass((s) => s.entities)
  const ringAt = useCameras((s) => s.ringAt)
  const camera = config.cameras?.list.find((c) => c.entity === entity)
  return <LiveViewer entity={entity} camera={camera} home={{ url: loadCredentials().url, ha, entities, hls: true }} ringAt={ringAt} onClose={cameras.close} />
}

/** The other home's doorbell, under its name. */
function VisitViewer({ entity, ringAt }: { entity: string; ringAt: number }) {
  const theirs = useOtherHome((s) => s.home)
  const found = homes()
  if (!theirs || !found) return null
  const camera = theirs.config.cameras?.list.find((c) => c.entity === entity)
  const home = { url: found.other.url, ha: otherHa, entities: theirs.entities, hls: false, place: found.other.name }
  return <LiveViewer entity={entity} camera={camera} home={home} ringAt={ringAt} onClose={cameras.closeVisit} />
}

function RecordingViewer({ event }: { event: CameraEvent }) {
  const urls = useCameras((s) => s.urls)
  const host = useRef<HTMLDivElement>(null)

  useEffect(() => {
    if (!event.video) return
    let cancelled = false
    cameras
      .resolveUrl(event.video)
      .then((url) => !cancelled && host.current && playRecording(url, host.current, (m) => useCameras.setState({ muted: m })))
      .catch((error) => console.warn('[paddock] recording', error))
    return () => {
      cancelled = true
      if (host.current) host.current.innerHTML = ''
    }
  }, [event])

  const now = Date.now()
  return (
    <CameraViewer
      layer={46}
      title={eventTitle(event)}
      status={eventWhen(event.t, now) + (event.video ? '' : t('events.pictureOnly'))}
      snapshot={event.img && urls[event.img] ? urls[event.img].url : ''}
      hostRef={host}
      onClose={cameras.closeRecording}
    />
  )
}

/** Camera live view and recordings, above every page. */
export function CameraOverlays() {
  const open = useCameras((s) => s.open)
  const openEvent = useCameras((s) => s.openEvent)
  const visit = useCameras((s) => s.visit)
  return (
    <>
      {open && <HomeViewer key={open} entity={open} />}
      {visit && <VisitViewer key={`other:${visit.camera}`} entity={visit.camera} ringAt={visit.ringAt} />}
      {openEvent && <RecordingViewer event={openEvent} />}
    </>
  )
}
