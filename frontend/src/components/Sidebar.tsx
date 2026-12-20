import ExpandMore from '@mui/icons-material/ExpandMore'
import Box from '@mui/material/Box'
import Collapse from '@mui/material/Collapse'
import List from '@mui/material/List'
import ListItemButton from '@mui/material/ListItemButton'
import { alpha, type Theme } from '@mui/material/styles'
import { useState } from 'react'
import { NavLink, useLocation } from 'react-router-dom'
import { useAuth } from '../auth/AuthContext'
import { isActivePath, navTree, type NavEntry, type NavItem } from '../navigation/navConfig'
import { Logo } from './Logo'

export const NAV_WIDTH = 280

const itemSx = (t: Theme) => ({
  minHeight: 44, mb: 0.5, px: 1.5, gap: 1.5, borderRadius: 1,
  typography: 'body2', fontWeight: 500, color: 'text.secondary',
  '&.active': {
    color: 'primary.main', fontWeight: 600,
    bgcolor: alpha(t.palette.primary.main, 0.08),
    '&:hover': { bgcolor: alpha(t.palette.primary.main, 0.16) },
  },
})

/**
 * Main navigation: top-level links plus expandable parent menus. The menu holding the current
 * page opens by itself; the user can open or close any menu.
 */
export function Sidebar({ onNavigate }: { onNavigate?: () => void }) {
  const { canAny } = useAuth()
  const { pathname } = useLocation()
  // Only menus the user has toggled are stored; the others follow the current page.
  const [toggled, setToggled] = useState<Record<string, boolean>>({})

  return (
    <Box component="nav" aria-label="Main navigation" sx={{ height: 1, display: 'flex', flexDirection: 'column' }}>
      <Box sx={{ px: 2.5, py: 3 }}>
        <Logo />
      </Box>
      <Box sx={{ px: 2, pb: 2, flexGrow: 1, overflowY: 'auto' }}>
        <List disablePadding>
          {navTree(canAny).map((entry) => (
            entry.type === 'link'
              ? <li key={entry.item.path}><TopLink item={entry.item} onNavigate={onNavigate} /></li>
              : (
                <Group
                  key={entry.label}
                  entry={entry}
                  pathname={pathname}
                  open={toggled[entry.label] ?? entry.items.some((i) => isActivePath(i.path, pathname))}
                  onToggle={(open) => setToggled((t) => ({ ...t, [entry.label]: open }))}
                  onNavigate={onNavigate}
                />
              )
          ))}
        </List>
      </Box>
    </Box>
  )
}

function TopLink({ item, onNavigate }: { item: NavItem; onNavigate?: () => void }) {
  return (
    <ListItemButton component={NavLink} to={item.path} end={item.path === '/'} onClick={onNavigate} sx={itemSx}>
      <item.icon fontSize="small" aria-hidden="true" />
      {item.label}
    </ListItemButton>
  )
}

function Group({ entry, pathname, open, onToggle, onNavigate }: {
  entry: Extract<NavEntry, { type: 'group' }>
  pathname: string
  open: boolean
  onToggle: (open: boolean) => void
  onNavigate?: () => void
}) {
  const active = entry.items.some((i) => isActivePath(i.path, pathname))
  const id = `nav-${entry.label.toLowerCase().replace(/\s+/g, '-')}`
  const Icon = entry.icon
  return (
    <li>
      <ListItemButton
        aria-expanded={open}
        aria-controls={id}
        onClick={() => onToggle(!open)}
        sx={(t) => ({
          ...itemSx(t),
          ...(active && { color: 'text.primary', fontWeight: 600, bgcolor: open ? 'transparent' : alpha(t.palette.grey[500], 0.08) }),
        })}
      >
        <Icon fontSize="small" aria-hidden="true" />
        <Box component="span" sx={{ flexGrow: 1 }}>{entry.label}</Box>
        <ExpandMore
          fontSize="small" aria-hidden="true"
          sx={{ transition: 'transform 0.2s', transform: open ? 'rotate(0deg)' : 'rotate(-90deg)', color: 'text.disabled' }}
        />
      </ListItemButton>
      <Collapse in={open} timeout="auto" unmountOnExit>
        <List
          id={id}
          disablePadding
          aria-label={entry.label}
          sx={(t) => ({
            position: 'relative', ml: 3, pl: 1.5, mb: 0.5,
            // Connector line from the parent to its pages.
            '&::before': {
              content: '""', position: 'absolute', left: 0, top: 4, bottom: 18,
              borderLeft: `2px solid ${alpha(t.palette.grey[500], 0.16)}`,
            },
          })}
        >
          {entry.items.map((item) => (
            <li key={item.path}>
              <ListItemButton
                component={NavLink}
                to={item.path}
                onClick={onNavigate}
                sx={(t) => ({
                  ...itemSx(t), minHeight: 36, position: 'relative',
                  '&::before': {
                    content: '""', position: 'absolute', left: -12, top: '50%', width: 10,
                    borderTop: `2px solid ${alpha(t.palette.grey[500], 0.16)}`,
                  },
                  '&.active': {
                    color: 'text.primary', fontWeight: 600, bgcolor: alpha(t.palette.grey[500], 0.08),
                    '&::before': { borderColor: t.palette.primary.main },
                  },
                })}
              >
                {item.label}
              </ListItemButton>
            </li>
          ))}
        </List>
      </Collapse>
    </li>
  )
}
