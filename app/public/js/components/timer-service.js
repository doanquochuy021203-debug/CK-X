/**
 * Timer Service
 * Handles timer functionality for the exam
 */

let timerDuration = 120; // Default timer duration in minutes
let remainingSeconds = 120 * 60; // Remaining time in seconds
let timerInterval = null;
let timerElement = null;
let onTimerEndCallback = null;
let isTimerRunning = false;
let isPaused = false;
const timeThresholds = [30, 10, 0]; // Time thresholds in minutes
let timeThresholdCallbacks = {}; // Callbacks for time thresholds
let processedThresholds = new Set(); // Track which thresholds have been processed

/**
 * Set timer duration
 * @param {number} duration - Duration in minutes
 */
function setTimerDuration(duration) {
    timerDuration = duration;
    remainingSeconds = Math.max(0, Math.round(duration * 60));
    // Reset processed thresholds when timer duration changes
    processedThresholds.clear();
}

/**
 * Format seconds as MM:SS
 * @param {number} totalSeconds - Total seconds remaining
 * @returns {string} Formatted time string
 */
function formatTime(totalSeconds) {
    const safeSeconds = Math.max(0, Math.floor(totalSeconds));
    const minutes = Math.floor(safeSeconds / 60);
    const seconds = safeSeconds % 60;
    return `${String(minutes).padStart(2, '0')}:${String(seconds).padStart(2, '0')}`;
}

/**
 * Register callbacks for specific time thresholds
 * @param {Object} callbacks - Object with threshold minutes as keys and callback functions as values
 */
function registerTimeThresholdCallbacks(callbacks) {
    timeThresholdCallbacks = { ...timeThresholdCallbacks, ...callbacks };
}

/**
 * Get remaining time
 * @returns {number} Remaining time in minutes
 */
function getRemainingTime() {
    return timerDuration;
}

/**
 * Get remaining time in seconds
 * @returns {number} Remaining time in seconds
 */
function getRemainingSeconds() {
    return remainingSeconds;
}

/**
 * Check if the timer is currently paused
 * @returns {boolean}
 */
function isTimerPaused() {
    return isPaused;
}

/**
 * Calculate remaining exam time in seconds based on exam info
 * Accounts for accumulated pause duration and active pause timestamp.
 * @param {Object} examInfo - The exam information object
 * @returns {number} Remaining time in seconds
 */
function calculateRemainingSeconds(examInfo) {
    // If exam hasn't started yet or no duration set, return default
    if (!examInfo.info?.examDurationInMinutes) {
        return getRemainingTime() * 60;
    }
    
    // Check if exam has ended
    if (examInfo.info?.events?.examEndTime) {
        return 0; // No time remaining if exam is finished
    }
    
    // If exam has started, calculate remaining time
    if (examInfo.info?.events?.examStartTime) {
        // Make sure we have a proper number value for startTime
        let startTime = examInfo.info.events.examStartTime;
        
        // Parse the timestamp to ensure it's a number (could be stored as string)
        if (typeof startTime === 'string') {
            startTime = parseInt(startTime, 10);
        }

        const totalPausedMs = Number(examInfo.info.events.totalPausedMs) || 0;
        let pausedAt = examInfo.info.events.pausedAt;
        if (typeof pausedAt === 'string') {
            pausedAt = parseInt(pausedAt, 10);
        }
        const effectiveNow = (pausedAt && !Number.isNaN(pausedAt)) ? pausedAt : Date.now();
        
        // Debug log to identify the issue
        console.log('Start time (epoch):', startTime);
        console.log('Effective time (epoch):', effectiveNow);
        console.log('Total paused (ms):', totalPausedMs);
        console.log('Exam duration (minutes):', examInfo.info.examDurationInMinutes);
        
        const durationMs = examInfo.info.examDurationInMinutes * 60 * 1000;
        const elapsedMs = Math.max(0, effectiveNow - startTime - totalPausedMs);
        const remainingMs = Math.max(0, durationMs - elapsedMs);
        
        // Debug log for troubleshooting
        console.log('Duration (ms):', durationMs);
        console.log('Elapsed (ms):', elapsedMs);
        console.log('Remaining (ms):', remainingMs);
        console.log('Remaining (seconds):', Math.ceil(remainingMs / 1000));
        
        return Math.ceil(remainingMs / 1000);
    }
    
    // Default: return full duration if exam hasn't started
    return examInfo.info.examDurationInMinutes * 60;
}

/**
 * Calculate remaining exam time based on exam info
 * @param {Object} examInfo - The exam information object
 * @returns {number} Remaining time in minutes
 */
function calculateRemainingTime(examInfo) {
    return Math.ceil(calculateRemainingSeconds(examInfo) / 60);
}

/**
 * Initialize the timer
 * @param {HTMLElement} element - DOM element to display the timer
 * @param {number} minutes - Timer duration in minutes
 * @param {Object} options - Optional configuration
 * @param {Function} options.onTimerEnd - Callback function when timer ends
 * @param {number} options.remainingSeconds - Exact remaining seconds (optional)
 */
function initTimer(element, minutes, options = {}) {
    timerElement = element;
    timerDuration = minutes;
    remainingSeconds = typeof options.remainingSeconds === 'number'
        ? Math.max(0, Math.floor(options.remainingSeconds))
        : Math.max(0, Math.round(minutes * 60));
    onTimerEndCallback = options.onTimerEnd;
    isPaused = false;
    
    // Reset processed thresholds when initializing new timer
    processedThresholds.clear();
    
    if (timerElement) {
        timerElement.classList.remove('timer-paused');
    }
    
    const mins = Math.floor(remainingSeconds / 60);
    const secs = remainingSeconds % 60;
    updateTimerDisplay(mins, secs);
}

/**
 * Check if a time threshold has been reached and trigger callback
 * @param {number} remainingMinutes - Remaining time in minutes
 * @param {number} remainingSeconds - Remaining time in seconds
 */
function checkTimeThresholds(remainingMinutes, remainingSeconds) {
    // Check each threshold
    timeThresholds.forEach(threshold => {
        // If we just crossed this threshold and haven't processed it yet
        if (remainingMinutes === threshold && 
            remainingSeconds === 0 && 
            !processedThresholds.has(threshold)) {
            
            // Mark as processed
            processedThresholds.add(threshold);
            
            // Call the registered callback if exists
            if (timeThresholdCallbacks[threshold]) {
                timeThresholdCallbacks[threshold](threshold);
            }
        }
    });
}

/**
 * Start the timer
 */
function startTimer() {
    if (isTimerRunning) return;
    isTimerRunning = true;
    isPaused = false;
    if (timerElement) {
        timerElement.classList.remove('timer-paused');
    }
    
    timerInterval = setInterval(() => {
        remainingSeconds--;
        
        if (remainingSeconds <= 0) {
            remainingSeconds = 0;
            stopTimer();
            updateTimerDisplay(0, 0);
            
            if (onTimerEndCallback) {
                onTimerEndCallback();
            }
            return;
        }
        
        const minutes = Math.floor(remainingSeconds / 60);
        const seconds = remainingSeconds % 60;
        
        // Check if we've hit any time thresholds
        checkTimeThresholds(minutes, seconds);
        
        updateTimerDisplay(minutes, seconds);
    }, 1000);
}

/**
 * Pause the timer while preserving remaining seconds
 */
function pauseTimer() {
    if (timerInterval) {
        clearInterval(timerInterval);
        timerInterval = null;
    }
    isTimerRunning = false;
    isPaused = true;
    if (timerElement) {
        timerElement.classList.add('timer-paused');
    }
}

/**
 * Resume a paused timer from the saved remaining seconds
 */
function resumeTimer() {
    if (!isPaused || remainingSeconds <= 0) return;
    startTimer();
}

/**
 * Stop the timer
 */
function stopTimer() {
    if (timerInterval) {
        clearInterval(timerInterval);
        timerInterval = null;
    }
    isTimerRunning = false;
    isPaused = false;
    if (timerElement) {
        timerElement.classList.remove('timer-paused');
    }
}

/**
 * Reset the timer
 */
function resetTimer() {
    stopTimer();
    timerDuration = 120; // Reset to default
    remainingSeconds = timerDuration * 60;
    processedThresholds.clear();
    if (timerElement) {
        updateTimerDisplay(timerDuration);
    }
}

/**
 * Update the timer display
 * @param {number} minutes - Minutes remaining
 * @param {number} seconds - Seconds remaining
 */
function updateTimerDisplay(minutes, seconds = 0) {
    if (!timerElement) return;
    
    const formattedMinutes = String(minutes).padStart(2, '0');
    const formattedSeconds = String(seconds).padStart(2, '0');
    
    timerElement.textContent = `${formattedMinutes}:${formattedSeconds}`;
    
    // Add visual warning when less than 5 minutes remaining
    if (minutes < 5) {
        timerElement.classList.add('timer-warning');
    } else {
        timerElement.classList.remove('timer-warning');
    }
}

// Export the timer service
export {
    setTimerDuration,
    getRemainingTime,
    getRemainingSeconds,
    isTimerPaused,
    formatTime,
    calculateRemainingSeconds,
    calculateRemainingTime,
    initTimer,
    startTimer,
    pauseTimer,
    resumeTimer,
    stopTimer,
    resetTimer,
    registerTimeThresholdCallbacks
}; 