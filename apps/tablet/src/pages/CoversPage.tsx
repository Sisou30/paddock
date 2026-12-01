import { CoverGroupHeader, CoverTile, HouseCoversCard } from '@paddock/ui'
import { bulkCovers, coverGroups, isOpen, type Cover } from '@paddock/core'
import { t } from '../i18n'
import { moveCovers, setCoverPosition, useCoverList } from '../stores/covers.store'
import { WithAutomations } from '../widgets/WithAutomations'
import styles from './CoversPage.module.css'

function statusFor(position: number) {
  return position >= 100 ? t('covers.open') : position <= 0 ? t('covers.closed') : t('covers.ajar')
}

function tooltipFor(position: number) {
  return position === 0 ? t('covers.closed') : position === 100 ? t('covers.open') : t('covers.openAt', { n: position })
}

function groupSummary(all: Cover[]) {
  const covers = bulkCovers(all)
  if (covers.length < 2) return ''
  const open = covers.filter(isOpen).length
  return open === 0 ? t('covers.allClosed') : open === covers.length ? t('covers.allOpen') : t('covers.someOpen', { n: open, total: covers.length })
}

export function CoversPage() {
  const covers = useCoverList()
  const groups = coverGroups(covers)
  // "open / close all" leave the windows that open alone (window: true): only their own tile moves them
  const bulk = bulkCovers(covers)
  const open = bulk.filter(isOpen).length

  return (
    // Four sections share the screen; with more, each keeps its own height (min-content) and the page scrolls
    <div className={styles.page} style={{ gridTemplateRows: `auto repeat(${groups.length}, minmax(min-content, 1fr))` }}>
      <HouseCoversCard
        title={t('covers.house')}
        summary={t('covers.houseOpen', { n: open, total: bulk.length })}
        openLabel={t('covers.openAll')}
        closeLabel={t('covers.closeAll')}
        onOpen={() => moveCovers(bulk, 'up')}
        onClose={() => moveCovers(bulk, 'down')}
      />
      {groups.map((group) => (
        <div key={group.name} className={styles.row}>
          <CoverGroupHeader title={group.name} summary={groupSummary(group.covers)} controls={bulkCovers(group.covers).length > 1} onCommand={(cmd) => moveCovers(bulkCovers(group.covers), cmd)} />
          {group.covers.map((cover) => (
            <WithAutomations key={cover.id} entity={cover.entity} name={cover.name} place="cover">
            <CoverTile
              name={cover.name}
              available={cover.available}
              position={cover.position}
              moving={cover.moving}
              statusFor={statusFor}
              tooltipFor={tooltipFor}
              offlineLabel={t('covers.offline')}
              draggingLabel={t('covers.adjusting')}
              movingLabel={(dir) => t(dir === 'up' ? 'covers.opening' : 'covers.closing')}
              onCommand={(cmd) => moveCovers([cover], cmd)}
              onPosition={(position, phase) => setCoverPosition(cover, position, phase)}
            />
            </WithAutomations>
          ))}
        </div>
      ))}
    </div>
  )
}
