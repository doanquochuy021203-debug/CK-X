/**
 * Clipboard Service
 * Handles clipboard-related functionality
 */

/**
 * Copy text to remote desktop clipboard via facilitator API
 * @param {string} content - Text content to copy
 * @returns {Promise<Response>}
 */
async function copyToRemoteClipboard(content) {
    const response = await fetch('/facilitator/api/v1/remote-desktop/clipboard', {
        method: 'POST',
        headers: {
            'Content-Type': 'application/json'
        },
        body: JSON.stringify({ content })
    });
    if (!response.ok) {
        throw new Error(`HTTP error! Status: ${response.status}`);
    }
    return response;
}

/**
 * Read text from remote desktop clipboard via facilitator API
 * @returns {Promise<string>}
 */
async function readFromRemoteClipboard() {
    const response = await fetch('/facilitator/api/v1/remote-desktop/clipboard');
    if (!response.ok) {
        throw new Error(`HTTP error! Status: ${response.status}`);
    }
    const data = await response.json();
    return typeof data.content === 'string' ? data.content : '';
}

/**
 * Copy text to the host machine clipboard with execCommand fallback for HTTP origins
 * @param {string} text - Text to copy
 * @returns {Promise<boolean>}
 */
async function copyTextToHost(text) {
    if (navigator.clipboard && navigator.clipboard.writeText) {
        try {
            await navigator.clipboard.writeText(text);
            return true;
        } catch (err) {
            console.warn('navigator.clipboard.writeText failed, falling back:', err);
        }
    }

    try {
        const textarea = document.createElement('textarea');
        textarea.value = text;
        textarea.setAttribute('readonly', '');
        textarea.style.position = 'fixed';
        textarea.style.top = '-9999px';
        textarea.style.left = '-9999px';
        document.body.appendChild(textarea);
        textarea.select();
        const copied = document.execCommand('copy');
        document.body.removeChild(textarea);
        return copied;
    } catch (err) {
        console.error('Fallback copy failed:', err);
        return false;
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
            copyToRemoteClipboard(codeText).catch(err => {
                console.error('Failed to copy to remote clipboard:', err);
            });
            
            // Copy to local clipboard
            copyTextToHost(codeText);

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
    copyToRemoteClipboard,
    readFromRemoteClipboard,
    copyTextToHost,
    setupInlineCodeCopy
}; 