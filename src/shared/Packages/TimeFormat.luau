local TimeFormat = {}

-- Formats a duration in seconds as "MM:SS" (e.g. 90 -> "01:30"), zero-padded.
function TimeFormat.Format(totalSeconds: number): string
	totalSeconds = math.max(0, math.floor(totalSeconds))
	local minutes = totalSeconds // 60
	local seconds = totalSeconds % 60
	return string.format("%02d:%02d", minutes, seconds)
end

return TimeFormat
