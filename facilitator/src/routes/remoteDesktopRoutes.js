const express = require('express');
const router = express.Router();
const remoteDesktopController = require('../controllers/remoteDesktopController');

/**
 * @route   POST /api/remote-desktop/clipboard
 * @desc    Copy content to remote desktop clipboard
 * @access  Private
 */
router.post('/clipboard', remoteDesktopController.copyToClipboard);

/**
 * @route   GET /api/remote-desktop/clipboard
 * @desc    Read content from remote desktop clipboard
 * @access  Private
 */
router.get('/clipboard', remoteDesktopController.getClipboard);

module.exports = router; 