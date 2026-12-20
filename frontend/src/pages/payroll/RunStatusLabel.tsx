import { Label } from '../../components/Label'
import type { PayrollRunStatus } from '../../types'
import { RUN_STATUS } from './payrollUtils'

export function RunStatusLabel({ status }: { status: PayrollRunStatus }) {
  const s = RUN_STATUS[status]
  return <Label color={s.color}>{s.text}</Label>
}
