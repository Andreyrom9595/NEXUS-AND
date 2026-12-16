include $(TOPDIR)/rules.mk

PKG_NAME:=nexusand

NEXUSAND_SOURCE_VERSION:=$(or $(NEXUSAND_PACKAGE_VERSION),$(NEXUSAND_VERSION))
NEXUSAND_HAS_RELEASE_VERSION:=$(if $(filter dev,$(NEXUSAND_SOURCE_VERSION)),,$(NEXUSAND_SOURCE_VERSION))
NEXUSAND_COMPILED_VERSION:=$(if $(NEXUSAND_HAS_RELEASE_VERSION),$(NEXUSAND_SOURCE_VERSION),$(or $(NEXUSAND_SOURCE_VERSION),dev))
NEXUSAND_RELEASE_VERSION_VALID:=$(if $(NEXUSAND_HAS_RELEASE_VERSION),$(shell printf '%s\n' '$(NEXUSAND_SOURCE_VERSION)' | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$$' && printf '1'),1)

ifeq ($(NEXUSAND_RELEASE_VERSION_VALID),)
$(error NEXUSAND_PACKAGE_VERSION and NEXUSAND_VERSION must use x.y.z format)
endif

PKG_VERSION:=$(or $(NEXUSAND_HAS_RELEASE_VERSION),0.0.0)
PKG_RELEASE:=

PKG_MAINTAINER:=ushan0v <ushan0v@users.noreply.github.com>
PKG_LICENSE:=GPL-2.0-or-later

include $(INCLUDE_DIR)/package.mk

define Package/nexusand
	SECTION:=net
	CATEGORY:=Network
	DEPENDS:=+ca-bundle +ucode +ucode-mod-fs +ucode-mod-resolv +ucode-mod-socket +ucode-mod-ubus +ucode-mod-uloop +ucode-mod-uci +uclient-fetch +kmod-nft-tproxy +nftables +kmod-nft-nat +ip +sing-box-forkop
	TITLE:=NEXUS-AND backend service
	URL:=https://github.com/Andreyrom9595/NEXUS-AND
	PKGARCH:=all
endef

define Package/nexusand/description
	Rule-based traffic routing for OpenWrt
endef

define Build/Configure
endef

define Build/Compile
endef

define Package/nexusand/prerm
#!/usr/bin/ucode

if (getenv("IPKG_INSTROOT") == null || getenv("IPKG_INSTROOT") == "")
	system("/usr/bin/nexusand package_prerm " + (ARGV[0] || "") + " >/dev/null 2>&1");

exit(0);
endef

define Package/nexusand/postinst
#!/bin/sh

[ -n "$${IPKG_INSTROOT}" ] && exit 0
NEXUSAND_LIB=/usr/lib/nexusand ucode -L /usr/lib/nexusand /usr/lib/nexusand/config/migration.uc migrate || exit $$?
NEXUSAND_BYTECODE_VALIDATION_TTL=0 /usr/bin/nexusand package_postinst
endef

define Package/nexusand/conffiles
/etc/config/nexusand
endef

define Package/nexusand/install
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/etc/init.d/nexusand $(1)/etc/init.d/nexusand
	$(INSTALL_BIN) ./files/etc/init.d/nexusand-state $(1)/etc/init.d/nexusand-state

	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) ./files/etc/config/nexusand $(1)/etc/config/nexusand
	$(INSTALL_DIR) $(1)/usr/share/nexusand
	$(INSTALL_DATA) ./files/etc/config/nexusand $(1)/usr/share/nexusand/default-config

	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) ./files/usr/bin/nexusand $(1)/usr/bin/nexusand

	$(INSTALL_DIR) $(1)/usr/lib/nexusand
	$(CP) ./files/usr/lib/. $(1)/usr/lib/nexusand/

	$(INSTALL_DIR) $(1)/usr/share/nftables.d/chain-pre/input
	$(INSTALL_DATA) ./files/usr/share/nftables.d/chain-pre/input/nexusand.nft $(1)/usr/share/nftables.d/chain-pre/input/nexusand.nft

	$(INSTALL_DIR) $(1)/lib/upgrade/keep.d
	$(INSTALL_DATA) ./files/lib/upgrade/keep.d/nexusand $(1)/lib/upgrade/keep.d/nexusand

	sed -i -e 's/__COMPILED_VERSION_VARIABLE__/$(NEXUSAND_COMPILED_VERSION)/g' $(1)/usr/lib/nexusand/core/constants.uc
endef

$(eval $(call BuildPackage,nexusand))
