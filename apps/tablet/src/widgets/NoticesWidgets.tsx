import { useState } from 'react'
import { ChipChoice, CloseButton, Sheet } from '@paddock/ui'
import { t } from '../i18n'
import { closeNotices, NOTICE_KINDS, saveNotices, testNotices, toggled, useNotices, type Notices, type NoticesSettings } from '../stores/notices.store'
import styles from './AlarmWidgets.module.css'

/** The notifications of the home besides the alarm: which phones, which kinds. Same settings on every screen. */
function NoticesSheet({ notices }: { notices: Notices }) {
  const [draft, setDraft] = useState<NoticesSettings>(notices.settings)
  const [error, setError] = useState('')
  const [tested, setTested] = useState(false)
  const change = (next: NoticesSettings) => {
    setError('')
    setDraft(next)
  }
  // a phone chosen earlier and gone since stays shown, to be taken off
  const phones = [
    ...notices.notifiers.map((n) => ({ id: n.service, label: n.name })),
    ...draft.phones.filter((s) => !notices.notifiers.some((n) => n.service === s)).map((s) => ({ id: s, label: t('alarm.edit.notifyGone') })),
  ]
  const kinds = NOTICE_KINDS.filter((k) => notices.kinds.includes(k)).map((k) => ({ id: k, label: t(`notices.kind.${k}`) }))

  async function test() {
    const refused = await testNotices(draft.phones)
    if (refused) return setError(t('alarm.problem.refused', { reason: refused }))
    setTested(true)
    setTimeout(() => setTested(false), 2500)
  }

  async function save() {
    const known = new Set(notices.notifiers.map((n) => n.service))
    const refused = await saveNotices({ ...draft, phones: draft.phones.filter((s) => known.has(s)) })
    if (!refused) return closeNotices()
    setError(t('alarm.problem.refused', { reason: refused }))
  }

  return (
    <Sheet onClose={closeNotices} className={styles.sheet}>
      <header className={styles.header}>
        <h2>{t('notices.title')}</h2>
        <CloseButton label={t('common.close')} onPress={closeNotices} />
      </header>
      <div className={styles.body}>
        <section className={styles.column}>
          <span className={styles.label}>{t('notices.kinds')}</span>
          {kinds.length ? (
            <ChipChoice options={kinds} selected={draft.kinds} onPress={(k) => change({ ...draft, kinds: toggled(draft.kinds, k as NoticesSettings['kinds'][number]) })} />
          ) : (
            <p className={styles.hint}>{t('notices.kindsNone')}</p>
          )}
          <p className={styles.hint}>{t('notices.kindsHint')}</p>
        </section>
        <section className={styles.column}>
          <span className={styles.label}>{t('alarm.edit.notify')}</span>
          {phones.length ? (
            <ChipChoice options={phones} selected={draft.phones} onPress={(s) => change({ ...draft, phones: toggled(draft.phones, s) })} />
          ) : (
            <p className={styles.hint}>{t('alarm.edit.notifyNone')}</p>
          )}
          <p className={styles.hint}>{t('notices.phonesHint')}</p>
          {draft.phones.length > 0 && (
            <div className={styles.codeRow}>
              <button className={styles.pill} onClick={test}>
                {t(tested ? 'alarm.edit.notifySent' : 'alarm.edit.notifyTest')}
              </button>
            </div>
          )}
        </section>
      </div>
      <footer className={styles.footer}>
        <span className={styles.error}>{error}</span>
        <button className={styles.save} onClick={save}>
          {t('alarm.save')}
        </button>
      </footer>
    </Sheet>
  )
}

/** Over any page, once opened from the Automations tab. */
export function NoticesOverlay() {
  const open = useNotices((s) => s.open)
  const notices = useNotices((s) => s.notices)
  const status = useNotices((s) => s.status)
  if (!open || status === 'loading') return null
  if (status === 'unsupported' || !notices) {
    return (
      <Sheet onClose={closeNotices} light className={styles.pad}>
        <header className={styles.header}>
          <h2>{t('notices.title')}</h2>
          <CloseButton label={t('common.close')} onPress={closeNotices} />
        </header>
        <p className={styles.hint}>{t('notices.unsupported')}</p>
      </Sheet>
    )
  }
  return <NoticesSheet notices={notices} />
}
