'use strict';
'require baseclass';
'require dom';
'require form';
'require fs';
'require network';
'require rpc';
'require tools.widgets as widgets';
'require uci';
'require ui';

import './helpers/structuredClonePolyfill';

// view/nexusand/nexusand.js hands this to view.extend().
export { NexusAndView } from './nexusand/entry';

// The tab builders, which the bundle checks use to build one tab at a time.
export {
  configureSectionSection,
  createSectionContent,
} from './nexusand/tabs/sections';
export {
  configureServerSection,
  createServerContent,
} from './nexusand/tabs/servers';
export { createSettingsContent } from './nexusand/tabs/settings';
// A check building one tab sets the core features the way NexusAndView reads them.
export { setCoreFeatures } from './nexusand/services/coreFeatures.service';
