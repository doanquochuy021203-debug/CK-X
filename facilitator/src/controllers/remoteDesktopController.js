const remoteDesktopService = require('../services/remoteDesktopService');
const logger = require('../utils/logger');

/**
 * Controller for handling remote desktop operations
 */
class RemoteDesktopController {
    /**
     * Copy content to remote desktop clipboard
     * @param {Object} req - Express request object
     * @param {Object} res - Express response object
     */
    async copyToClipboard(req, res) {
        try {
            const { content } = req.body;
            
            if (!content) {
                return res.sendStatus(400);
            }

            await remoteDesktopService.copyToClipboard(content);
            res.sendStatus(204);
            
        } catch (error) {
            logger.error('Error in copyToClipboard controller', {
                error: error.message
            });
            res.sendStatus(500);
        }
    }

    /**
     * Read content from remote desktop clipboard
     * @param {Object} req - Express request object
     * @param {Object} res - Express response object
     */
    async getClipboard(req, res) {
        try {
            const content = await remoteDesktopService.getClipboard();
            res.status(200).json({ content });
        } catch (error) {
            logger.error('Error in getClipboard controller', {
                error: error.message
            });
            res.status(500).json({ error: 'Failed to read clipboard' });
        }
    }
}

module.exports = new RemoteDesktopController(); 