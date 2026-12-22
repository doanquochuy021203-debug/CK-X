/**
 * Clipboard Service
 * Handles clipboard-related functionality
 */

/**
 * Copy text to remote desktop clipboard via facilitator API
 * @param {string} content - Text content to copy
 * @private
 */
async function copyToRemoteClipboard(content) {
    try {
        // Fire and forget API call
        fetch('/facilitator/api/v1/remote-desktop/clipboard', {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json'
            },
            body: JSON.stringify({ content })
        });
    } catch (error) {
        console.error('Failed to copy to remote clipboard:', error);
        // Don't throw error as this is a non-critical operation
    }
}

/**
 * Setup click-to-copy functionality for inline code elements
 * Uses event delegation to handle all inline-code elements
 */
function setupInlineCodeCopy() {
    document.addEventListener('click', function(event) {
        const target = event.target && event.target.closest ? event.target.closest('.inline-code, .code-block') : null;
        if (target) {
            const isCodeBlock = target.classList.contains('code-block');
            const codeText = isCodeBlock
                ? (target.querySelector('code') || target).textContent.trim()
                : target.textContent;

            // Copy to remote desktop clipboard
            copyToRemoteClipboard(codeText);
            
            // Copy to local clipboard
            if (navigator.clipboard && navigator.clipboard.writeText) {
                navigator.clipboard.writeText(codeText).catch(err => {
                    console.error('Could not copy text to clipboard:', err);
                });
            }

            // Instant visual feedback so the user knows it copied
            target.classList.add('copied');
            clearTimeout(target._copyTimer);
            target._copyTimer = setTimeout(() => {
                target.classList.remove('copied');
            }, 900);
        }
    });
}

export {
    setupInlineCodeCopy
}; 