import { Icon, Sheet } from '@paddock/ui'
import { maxPinned, movePinned, togglePinned, type Bar } from '@paddock/core'
import { t } from '../i18n'
import { closeMenu, editMenu, saveMenu, useMenu, useNavigation } from '../stores/navigation.store'
import { useUi } from '../stores/ui.store'
import { TABS } from '../shell/tabs'
import styles from './NavigationMenu.module.css'

const WIDTH = 440

/**
 * The other screens behind ⋯ (tablet) or Plus (phone); "Edit" chooses the screens of the bar, for every screen
 * of the home. On a phone the window is a sheet rising from the bottom.
 */
export function NavigationMenu({ bar = 'main' }: { bar?: Bar }) {
  const open = useNavigation((s) => s.open)
  const at = useNavigation((s) => s.at)
  const editing = useNavigation((s) => s.editing)
  const editable = useNavigation((s) => s.editable)
  const saved = useNavigation((s) => s.saved[bar])
  const view = useUi((s) => s.view)
  const go = useUi((s) => s.go)
  const menu = useMenu(bar)
  const max = maxPinned(bar)
  const save = (screens: string[] | null) => saveMenu(bar, screens)
  if (!open) return null
  const tab = (id: string) => TABS.find((x) => x.id === id)!
  const full = menu.main.length >= max
  const frame = { top: 84, left: Math.max(24, at - WIDTH), width: WIDTH, right: 'auto', bottom: 'auto' }

  return (
    <Sheet light frame={frame} className={editing ? `${styles.panel} ${styles.editing}` : styles.panel} onClose={closeMenu}>
      <header className={styles.head}>
        <span className={styles.title}>{t(editing ? 'nav.inBar' : 'nav.more')}</span>
        {editable && (
          <button className={styles.edit} onClick={() => editMenu(!editing)}>
            {t(editing ? 'nav.done' : 'nav.edit')}
          </button>
        )}
      </header>

      {editing && (
        <ul className={styles.pinned}>
          {menu.main.map((id, i) => (
            <li key={id} className={styles.row}>
              <Icon name={tab(id).icon} size={22} />
              <span className={styles.rowName}>{t(tab(id).label)}</span>
              <button className={styles.small} title={t('nav.left')} disabled={i === 0} onClick={() => save(movePinned(menu.main, id, -1))}>
                <Icon name="chevron_left" size={22} />
              </button>
              <button className={styles.small} title={t('nav.right')} disabled={i === menu.main.length - 1} onClick={() => save(movePinned(menu.main, id, 1))}>
                <Icon name="chevron_right" size={22} />
              </button>
              <button className={styles.small} title={t('nav.unpin')} disabled={menu.main.length === 1} onClick={() => save(togglePinned(menu.main, id, max))}>
                <Icon name="remove" size={22} />
              </button>
            </li>
          ))}
        </ul>
      )}

      {editing && <span className={styles.title}>{t('nav.more')}</span>}
      {menu.more.length > 0 ? (
        <div className={styles.grid}>
          {menu.more.map((id) => (
            <button
              key={id}
              className={id === view && !editing ? `${styles.tile} ${styles.current}` : styles.tile}
              disabled={editing && full}
              onClick={() => {
                if (editing) return save(togglePinned(menu.main, id, max))
                go(id as typeof view)
                closeMenu()
              }}
            >
              <Icon name={tab(id).icon} size={editing ? 22 : 28} />
              <span>{t(tab(id).label)}</span>
              {editing && <Icon name="add_circle" size={20} className={styles.badge} />}
            </button>
          ))}
        </div>
      ) : (
        <p className={styles.hint}>{t('nav.allInBar')}</p>
      )}

      <footer className={styles.foot}>
        {editing ? (
          <>
            <span className={styles.hint}>{t(full ? 'nav.full' : 'nav.hint', { n: max })}</span>
            {saved !== null && (
              <button className={styles.reset} onClick={() => save(null)}>
                {t('nav.reset')}
              </button>
            )}
          </>
        ) : (
          !editable && <span className={styles.hint}>{t('nav.yamlOnly')}</span>
        )}
      </footer>
    </Sheet>
  )
}
