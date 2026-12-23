import { useState } from 'react'
import { PoolControls, SwitchTile, type SwitchTileProps } from '@paddock/ui'
import { durationText, optionLabel, type PoolPumpConfig } from '@paddock/core'
import { t } from '../i18n'
import { selectOption, usePoolPump } from '../stores/devices.store'
import { WithAutomations } from './WithAutomations'

/** The pool pump: a device tile with, when paddock.yaml names them, its boost, its way of scheduling and the time left. */
export function PoolPumpWidget({ pump, tile }: { pump: PoolPumpConfig; tile: SwitchTileProps }) {
  const { boost, program, remaining } = usePoolPump(pump)
  const [chosen, setChosen] = useState(0)
  const index = Math.min(chosen, (boost?.durations.length ?? 1) - 1)
  const status = [
    tile.status,
    boost?.running ? t('outdoor.boostRunning', { time: optionLabel(pump.labels, boost.running) }) : null,
    remaining ? t('outdoor.remaining', { time: durationText(remaining) }) : null,
  ]
    .filter(Boolean)
    .join(' · ')
  const footer =
    boost || program ? (
      <PoolControls
        program={
          program
            ? { options: program.options.map((id) => ({ id, label: optionLabel(pump.labels, id) })), value: program.current ?? '', onChange: (id) => selectOption(pump.program!, id) }
            : undefined
        }
        boost={
          !boost
            ? undefined
            : boost.running
              ? { running: true, stopLabel: t('outdoor.boostStop'), onStop: () => selectOption(pump.boost!, boost.stop) }
              : {
                  running: false,
                  duration: optionLabel(pump.labels, boost.durations[index]),
                  label: t('outdoor.boost'),
                  lessLabel: t('outdoor.boostLess'),
                  moreLabel: t('outdoor.boostMore'),
                  onLess: index > 0 ? () => setChosen(index - 1) : undefined,
                  onMore: index < boost.durations.length - 1 ? () => setChosen(index + 1) : undefined,
                  onStart: () => selectOption(pump.boost!, boost.durations[index]),
                }
        }
      />
    ) : undefined
  return (
    // with a second row, the bottom right corner is taken: the badge goes beside the icon
    <WithAutomations entity={pump.entity} name={pump.name} place={footer ? 'light' : 'corner'}>
      <SwitchTile {...tile} status={status} footer={footer} />
    </WithAutomations>
  )
}
