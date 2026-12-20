import MenuIcon from '@mui/icons-material/Menu'
import Avatar from '@mui/material/Avatar'
import Box from '@mui/material/Box'
import Divider from '@mui/material/Divider'
import Drawer from '@mui/material/Drawer'
import IconButton from '@mui/material/IconButton'
import MenuItem from '@mui/material/MenuItem'
import MenuList from '@mui/material/MenuList'
import Popover from '@mui/material/Popover'
import Stack from '@mui/material/Stack'
import { alpha } from '@mui/material/styles'
import Tooltip from '@mui/material/Tooltip'
import Typography from '@mui/material/Typography'
import { useState } from 'react'
import { Outlet, useLocation } from 'react-router-dom'
import { useAuth } from '../auth/AuthContext'
import { initials } from '../utils/format'
import { ErrorBoundary } from './ErrorBoundary'
import { Label } from './Label'
import { NAV_WIDTH, Sidebar } from './Sidebar'

export function Layout() {
  const { user, logout } = useAuth()
  const location = useLocation()
  const [mobileOpen, setMobileOpen] = useState(false)
  const [anchor, setAnchor] = useState<HTMLElement | null>(null)
  if (!user) return null

  const scope = user.org_wide
    ? 'Organization-wide'
    : [...user.access_scopes.departments.map((d) => d.name), ...user.access_scopes.countries].join(' · ') ||
      'No scope assigned'

  return (
    <Box sx={{ display: 'flex', minHeight: '100vh' }}>
      <Box
        sx={(t) => ({
          display: { xs: 'none', lg: 'block' }, width: NAV_WIDTH, flexShrink: 0,
          position: 'fixed', inset: '0 auto 0 0',
          borderRight: `1px dashed ${alpha(t.palette.grey[500], 0.12)}`,
        })}
      >
        <Sidebar />
      </Box>
      <Drawer open={mobileOpen} onClose={() => setMobileOpen(false)} slotProps={{ paper: { sx: { width: NAV_WIDTH } } }} sx={{ display: { lg: 'none' } }}>
        <Sidebar onNavigate={() => setMobileOpen(false)} />
      </Drawer>

      <Box sx={{ flexGrow: 1, minWidth: 0, pl: { lg: `${NAV_WIDTH}px` }, display: 'flex', flexDirection: 'column' }}>
        <Box
          component="header"
          sx={(t) => ({
            position: 'sticky', top: 0, zIndex: t.zIndex.appBar, height: { xs: 64, md: 72 },
            px: { xs: 2, md: 5 }, display: 'flex', alignItems: 'center', gap: 1.5,
            bgcolor: alpha(t.palette.background.default, 0.8), backdropFilter: 'blur(6px)',
          })}
        >
          <IconButton aria-label="Open navigation" onClick={() => setMobileOpen(true)} sx={{ display: { lg: 'none' } }}>
            <MenuIcon />
          </IconButton>
          <Box sx={{ flexGrow: 1 }} />
          <Tooltip title="Your data access scope">
            <span><Label color={user.org_wide ? 'primary' : 'info'}>{scope}</Label></span>
          </Tooltip>
          <IconButton aria-label="Account" onClick={(e) => setAnchor(e.currentTarget)} sx={{ p: 0.25 }}>
            <Avatar sx={{ width: 40, height: 40, bgcolor: 'primary.lighter', color: 'primary.darker', fontSize: 15, fontWeight: 700 }}>
              {initials(user.name)}
            </Avatar>
          </IconButton>
          <Popover
            open={!!anchor}
            anchorEl={anchor}
            onClose={() => setAnchor(null)}
            anchorOrigin={{ vertical: 'bottom', horizontal: 'right' }}
            transformOrigin={{ vertical: 'top', horizontal: 'right' }}
            slotProps={{ paper: { sx: { width: 240, mt: 1 } } }}
          >
            <Box sx={{ p: 2 }}>
              <Typography variant="subtitle2" noWrap>{user.name}</Typography>
              <Typography variant="body2" sx={{ color: 'text.secondary' }} noWrap>{user.email}</Typography>
              <Stack direction="row" sx={{ mt: 1, flexWrap: 'wrap', gap: 0.5 }}>
                {user.roles.length ? user.roles.map((r) => <Label key={r.key} color="primary">{r.name}</Label>) : <Label>No role</Label>}
              </Stack>
            </Box>
            <Divider sx={{ borderStyle: 'dashed' }} />
            <MenuList aria-label="Account actions" sx={{ p: 1 }}>
            <MenuItem onClick={() => void logout()} sx={{ borderRadius: 1, color: 'error.main', fontWeight: 600 }}>
              Sign out
            </MenuItem>
            <MenuItem onClick={() => void logout(true)} sx={{ borderRadius: 1, color: 'text.secondary', typography: 'body2' }}>
              Sign out on all devices
            </MenuItem>
            </MenuList>
          </Popover>
        </Box>

        <Box component="main" sx={{ flexGrow: 1, px: { xs: 2, md: 5 }, pt: 1, pb: 8, maxWidth: 1400, width: 1, mx: 'auto' }}>
          <ErrorBoundary key={location.pathname}>
            <Outlet />
          </ErrorBoundary>
        </Box>
      </Box>
    </Box>
  )
}
