import Box from '@mui/material/Box'
import Typography from '@mui/material/Typography'

export function Logo({ withText = true }: { withText?: boolean }) {
  return (
    <Box sx={{ display: 'flex', alignItems: 'center', gap: 1.25 }}>
      <Box
        aria-hidden="true"
        sx={(t) => ({
          width: 36, height: 36, borderRadius: 1.25, display: 'grid', placeItems: 'center',
          color: 'common.white', fontWeight: 800, fontSize: 18,
          background: `linear-gradient(135deg, ${t.palette.primary.light}, ${t.palette.primary.dark})`,
        })}
      >
        ₹
      </Box>
      {withText && <Typography variant="subtitle1" sx={{ fontWeight: 700 }}>Salary Assessment</Typography>}
    </Box>
  )
}
