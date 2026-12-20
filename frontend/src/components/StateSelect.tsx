import MenuItem from '@mui/material/MenuItem'
import TextField, { type TextFieldProps } from '@mui/material/TextField'
import { useIndianStates } from '../hooks/useIndianStates'

type Props = Omit<TextFieldProps, 'select' | 'children'> & {
  /** Offer a "Not set" option (value ""). */
  allowEmpty?: boolean
}

/**
 * Picks an Indian state or union territory (the work state that decides
 * Professional Tax), from the backend's list. Takes every TextField prop.
 */
export function StateSelect({ allowEmpty = false, label = 'Work state', value, ...props }: Props) {
  const { states } = useIndianStates()
  const current = typeof value === 'string' ? value : ''
  // Until the list arrives, keep the current value selectable (shown as its code).
  const pending = current !== '' && !states.some((s) => s.code === current)
  return (
    <TextField select label={label} value={current} {...props}>
      {allowEmpty && <MenuItem value=""><em>Not set</em></MenuItem>}
      {pending && <MenuItem value={current}>{current}</MenuItem>}
      {states.map(({ code, name }) => <MenuItem key={code} value={code}>{name}</MenuItem>)}
    </TextField>
  )
}
