import CheckCircleOutlined from '@mui/icons-material/CheckCircleOutlined'
import ErrorOutlined from '@mui/icons-material/ErrorOutlined'
import ExpandMore from '@mui/icons-material/ExpandMore'
import InfoOutlined from '@mui/icons-material/InfoOutlined'
import WarningAmberOutlined from '@mui/icons-material/WarningAmberOutlined'
import Box from '@mui/material/Box'
import Card from '@mui/material/Card'
import CardHeader from '@mui/material/CardHeader'
import Collapse from '@mui/material/Collapse'
import IconButton from '@mui/material/IconButton'
import Link from '@mui/material/Link'
import Stack from '@mui/material/Stack'
import { alpha } from '@mui/material/styles'
import Typography from '@mui/material/Typography'
import { useState } from 'react'
import { Link as RouterLink } from 'react-router-dom'
import type { Severity, Todo } from './types'

const ICON = { error: ErrorOutlined, warning: WarningAmberOutlined, info: InfoOutlined }

/** Things waiting on this user, worst first. */
export function TodoCard({ todos }: { todos: Todo[] }) {
  const order: Severity[] = ['error', 'warning', 'info']
  const sorted = [...todos].sort((a, b) => order.indexOf(a.severity) - order.indexOf(b.severity))
  return (
    <Card sx={{ height: 1 }}>
      <CardHeader title="To-do" subheader={todos.length ? `${todos.length} ${todos.length === 1 ? 'item needs' : 'items need'} attention` : undefined} />
      <Stack spacing={1} sx={{ p: 2, pt: 1.5 }}>
        {sorted.map((t) => <TodoRow key={t.key} todo={t} />)}
        {todos.length === 0 && (
          <Stack spacing={1} sx={{ py: 5, alignItems: 'center', color: 'text.secondary' }}>
            <CheckCircleOutlined sx={{ fontSize: 40, color: 'success.main' }} />
            <Typography variant="body2">You&apos;re all caught up.</Typography>
          </Stack>
        )}
      </Stack>
    </Card>
  )
}

function TodoRow({ todo }: { todo: Todo }) {
  const [open, setOpen] = useState(false)
  const Icon = ICON[todo.severity]
  const single = todo.items.length === 1 ? todo.items[0] : null
  return (
    <Box sx={(t) => ({ borderRadius: 1.5, bgcolor: alpha(t.palette[todo.severity].main, 0.06) })}>
      <Stack direction="row" spacing={1.5} sx={{ p: 1.5, alignItems: 'center' }}>
        <Icon sx={{ color: `${todo.severity}.main`, fontSize: 22 }} aria-hidden />
        <Box sx={{ flexGrow: 1, minWidth: 0 }}>
          <Typography variant="subtitle2">{todo.label}</Typography>
          {single && (
            <Link component={RouterLink} to={single.link} variant="body2" underline="hover">{single.label}</Link>
          )}
        </Box>
        <Box
          aria-label={`${todo.count} item${todo.count === 1 ? '' : 's'}`}
          sx={{ minWidth: 28, px: 0.75, py: 0.25, borderRadius: 1, textAlign: 'center', typography: 'subtitle2', color: `${todo.severity}.dark`, bgcolor: 'background.paper' }}
        >
          {todo.count}
        </Box>
        {todo.items.length > 1 && (
          <IconButton size="small" aria-label={`${open ? 'Hide' : 'Show'} ${todo.label}`} aria-expanded={open} onClick={() => setOpen(!open)}>
            <ExpandMore sx={{ transform: open ? 'rotate(180deg)' : 'none', transition: 'transform 0.2s' }} />
          </IconButton>
        )}
      </Stack>
      {todo.items.length > 1 && (
        <Collapse in={open}>
          <Stack component="ul" spacing={0.75} sx={{ m: 0, pb: 1.5, pl: 6.5, pr: 1.5 }}>
            {todo.items.map((i) => (
              <li key={i.link + i.label}>
                <Link component={RouterLink} to={i.link} variant="body2" underline="hover">{i.label}</Link>
              </li>
            ))}
            {todo.count > todo.items.length && (
              <Typography component="li" variant="caption" sx={{ color: 'text.secondary', listStyle: 'none' }}>
                and {todo.count - todo.items.length} more
              </Typography>
            )}
          </Stack>
        </Collapse>
      )}
    </Box>
  )
}
