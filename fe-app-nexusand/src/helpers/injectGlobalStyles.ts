import { GlobalStyles } from '../styles';

const NEXUSAND_GLOBAL_STYLES_ID = 'nexusand-global-styles-v3';

export function injectGlobalStyles() {
  if (document.getElementById(NEXUSAND_GLOBAL_STYLES_ID)) {
    return;
  }

  document.head.insertAdjacentHTML(
    'beforeend',
    `
        <style id="${NEXUSAND_GLOBAL_STYLES_ID}">
          ${GlobalStyles}
        </style>
    `,
  );
}
