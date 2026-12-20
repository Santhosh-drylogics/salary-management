import AccountTreeOutlined from '@mui/icons-material/AccountTreeOutlined'
import AdminPanelSettingsOutlined from '@mui/icons-material/AdminPanelSettingsOutlined'
import BadgeOutlined from '@mui/icons-material/BadgeOutlined'
import CalculateOutlined from '@mui/icons-material/CalculateOutlined'
import CorporateFareOutlined from '@mui/icons-material/CorporateFareOutlined'
import DashboardOutlined from '@mui/icons-material/DashboardOutlined'
import FolderZipOutlined from '@mui/icons-material/FolderZipOutlined'
import GavelOutlined from '@mui/icons-material/GavelOutlined'
import GroupsOutlined from '@mui/icons-material/GroupsOutlined'
import HistoryOutlined from '@mui/icons-material/HistoryOutlined'
import ManageAccountsOutlined from '@mui/icons-material/ManageAccountsOutlined'
import PaymentsOutlined from '@mui/icons-material/PaymentsOutlined'
import SettingsSuggestOutlined from '@mui/icons-material/SettingsSuggestOutlined'
import TuneOutlined from '@mui/icons-material/TuneOutlined'
import UploadFileOutlined from '@mui/icons-material/UploadFileOutlined'
import type { SvgIconComponent } from '@mui/icons-material'
import type { Permission } from '../types'

export interface NavItem {
  label: string
  path: string
  /** User needs at least one of these to see the item and open the route. */
  anyOf: Permission[]
  section: 'Overview' | 'Payroll' | 'Organization' | 'Payroll setup' | 'Administration'
  icon: SvgIconComponent
}

export const NAV_ITEMS: NavItem[] = [
  { label: 'Dashboard', path: '/', anyOf: ['employees.read'], section: 'Overview', icon: DashboardOutlined },
  { label: 'Employees', path: '/employees', anyOf: ['employees.read'], section: 'Overview', icon: GroupsOutlined },
  { label: 'Payroll runs', path: '/payroll', anyOf: ['payroll.read'], section: 'Payroll', icon: CalculateOutlined },
  { label: 'My exports', path: '/exports', anyOf: ['salaries.read', 'payroll.read'], section: 'Payroll', icon: FolderZipOutlined },
  { label: 'Departments', path: '/departments', anyOf: ['departments.manage'], section: 'Organization', icon: AccountTreeOutlined },
  { label: 'Designations', path: '/designations', anyOf: ['designations.manage'], section: 'Organization', icon: BadgeOutlined },
  { label: 'Salary components', path: '/salary-components', anyOf: ['salary_components.manage'], section: 'Payroll setup', icon: TuneOutlined },
  { label: 'Salary structures', path: '/salary-structures', anyOf: ['salary_structures.manage'], section: 'Payroll setup', icon: PaymentsOutlined },
  { label: 'Statutory rules', path: '/statutory', anyOf: ['statutory_settings.manage'], section: 'Payroll setup', icon: GavelOutlined },
  { label: 'Import employees', path: '/import', anyOf: ['employees.create'], section: 'Payroll setup', icon: UploadFileOutlined },
  { label: 'Users', path: '/users', anyOf: ['users.manage'], section: 'Administration', icon: ManageAccountsOutlined },
  { label: 'Roles & permissions', path: '/roles', anyOf: ['roles.manage'], section: 'Administration', icon: AdminPanelSettingsOutlined },
  { label: 'Audit log', path: '/audit-logs', anyOf: ['audit_logs.read'], section: 'Administration', icon: HistoryOutlined },
]

export type NavSection = NavItem['section']

/** Parent menus in the sidebar. Overview items are top-level links. */
export const NAV_GROUPS: Record<Exclude<NavSection, 'Overview'>, { icon: SvgIconComponent }> = {
  Payroll: { icon: CalculateOutlined },
  Organization: { icon: CorporateFareOutlined },
  'Payroll setup': { icon: SettingsSuggestOutlined },
  Administration: { icon: AdminPanelSettingsOutlined },
}

export type NavEntry =
  | { type: 'link'; item: NavItem }
  | { type: 'group'; label: Exclude<NavSection, 'Overview'>; icon: SvgIconComponent; items: NavItem[] }

/**
 * The sidebar tree for a user: Overview items as links, other sections as expandable groups.
 * A group with only one permitted page is shown as that page's link instead.
 */
export function navTree(canAny: (ps: Permission[]) => boolean): NavEntry[] {
  const entries: NavEntry[] = []
  for (const item of visibleNavItems(canAny)) {
    if (item.section === 'Overview') {
      entries.push({ type: 'link', item })
      continue
    }
    const group = entries.find((e): e is Extract<NavEntry, { type: 'group' }> => e.type === 'group' && e.label === item.section)
    if (group) group.items.push(item)
    else entries.push({ type: 'group', label: item.section, icon: NAV_GROUPS[item.section].icon, items: [item] })
  }
  return entries.map((e) => (e.type === 'group' && e.items.length === 1 ? { type: 'link', item: e.items[0]! } : e))
}

/** True when the current path is this page or one of its sub-pages. */
export function isActivePath(itemPath: string, pathname: string) {
  return itemPath === '/' ? pathname === '/' : pathname === itemPath || pathname.startsWith(`${itemPath}/`)
}

export function visibleNavItems(canAny: (ps: Permission[]) => boolean): NavItem[] {
  return NAV_ITEMS.filter((item) => canAny(item.anyOf))
}

export function requiredFor(path: string): Permission[] | undefined {
  return NAV_ITEMS.find((item) => item.path === path)?.anyOf
}
