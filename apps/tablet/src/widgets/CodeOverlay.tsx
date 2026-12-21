import { useState } from 'react'
import { create } from 'zustand'
import { CloseButton, Keypad, Sheet } from '@paddock/ui'
import { actionCode, type HomeActionConfig } from '@paddock/core'
import { t } from '../i18n'
import styles from './AlarmWidgets.module.css'

/** A quick action with a code (`home.actions[].code`): the keypad over the page, then the press. */
const useAsk = create<{ cfg: HomeActionConfig | null; then: (() => void) | null }>()(() => ({ cfg: null, then: null }))

export const askCode = (cfg: HomeActionConfig, then: () => void) => useAsk.setState({ cfg, then })
const close = () => useAsk.setState({ cfg: null, then: null })

export function CodeOverlay() {
  const cfg = useAsk((s) => s.cfg)
  const then = useAsk((s) => s.then)
  const [wrong, setWrong] = useState(0)
  if (!cfg || !then) return null
  return (
    <Sheet onClose={close} light className={styles.pad}>
      <header className={styles.header}>
        <h2>{cfg.name}</h2>
        <CloseButton label={t('common.close')} onPress={close} />
      </header>
      <Keypad
        key={wrong}
        message={wrong ? t('alarm.code.wrong') : t('quick.codeAsked')}
        error={wrong > 0}
        submitLabel={t('alarm.code.ok')}
        eraseLabel={t('alarm.code.erase')}
        onSubmit={(typed) => {
          // a lock for children, compared here: the code is in paddock.yaml anyway
          if (typed !== actionCode(cfg)) return setWrong((n) => n + 1)
          setWrong(0)
          close()
          then()
        }}
      />
    </Sheet>
  )
}
