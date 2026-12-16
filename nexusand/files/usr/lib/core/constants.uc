// NEXUS-AND's own names, paths and marks; the sing-box configuration's are in singbox/constants.uc.

return {
    NEXUSAND_VERSION: "__COMPILED_VERSION_VARIABLE__",
    NEXUSAND_CONFIG_NAME: "nexusand",
    NEXUSAND_BIN: "/usr/bin/nexusand",
    NEXUSAND_SERVICE_INIT: "/etc/init.d/nexusand",
    // START in the init script, which names its rc.d links.
    NEXUSAND_START_PRIORITY: "99",
    NEXUSAND_RELEASE_REPO: "disabled/disabled",
    NEXUSAND_LUCI_VIEW_DIR: "/www/luci-static/resources/view/nexusand",
    NEXUSAND_LUCI_I18N_DOMAIN: "nexusand",
    // Tags match at the start of a message, so a LuCI login on a NEXUS-AND page stays out.
    NEXUSAND_LOG_PATTERN: "^\\(nexusand\\|sing-box\\)\\|^procd: .*\\(nexusand\\|sing-box\\)",

    RT_TABLE_NAME: "nexusand",

    NFT_TABLE_NAME: "NexusAndTable",
    NFT_LOCALV4_SET_NAME: "localv4",
    NFT_LOCALV6_SET_NAME: "localv6",
    NFT_INTERFACE_SET_NAME: "nexusand_interfaces",
    NFT_PAUSE_CHAIN_NAME: "capture_pause",
    NFT_FAKEIP_MARK: "0x04000000",
    NFT_OUTBOUND_MARK: "0x08000000",
    // What the router itself sends to sing-box: a mark of its own keeps rule 104 off its lookups.
    NFT_ROUTER_MARK: "0x10000000",
    // A redirect hooked earlier would take a query before NEXUS-AND sees it.
    NFT_DNS_REDIRECT_PRIORITY: -101,
    NFT_SYSTEM_DNS_REDIRECT_PRIORITY: -100,

    SB_REQUIRED_VERSION: "1.14.4-r1"
};
