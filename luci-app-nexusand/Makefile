include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-nexusand

NEXUSAND_SOURCE_VERSION:=$(or $(NEXUSAND_PACKAGE_VERSION),$(NEXUSAND_VERSION))
NEXUSAND_HAS_RELEASE_VERSION:=$(if $(filter dev,$(NEXUSAND_SOURCE_VERSION)),,$(NEXUSAND_SOURCE_VERSION))
NEXUSAND_COMPILED_VERSION:=$(if $(NEXUSAND_HAS_RELEASE_VERSION),$(NEXUSAND_SOURCE_VERSION),$(or $(NEXUSAND_SOURCE_VERSION),dev))
NEXUSAND_RELEASE_VERSION_VALID:=$(if $(NEXUSAND_HAS_RELEASE_VERSION),$(shell printf '%s\n' '$(NEXUSAND_SOURCE_VERSION)' | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$$' && printf '1'),1)

ifeq ($(NEXUSAND_RELEASE_VERSION_VALID),)
$(error NEXUSAND_PACKAGE_VERSION and NEXUSAND_VERSION must use x.y.z format)
endif

PKG_VERSION:=0.4.9
PKG_RELEASE:=
PKG_PO_VERSION:=$(PKG_VERSION)

LUCI_TITLE:=LuCI NEXUS-AND app
LUCI_DEPENDS:=+luci-base +nexusand
LUCI_PKGARCH:=all
LUCI_LANG.ru:=Русский (Russian)
LUCI_LANG.en:=English
LUCI_MAINTAINER:=ushan0v <ushan0v@users.noreply.github.com>
LUCI_DESCRIPTION:=Web interface for NEXUS-AND
LUCI_MINIFY_JS:=0

PKG_LICENSE:=GPL-2.0-or-later
LUCI_LANGUAGES:=en ru

define Build/Prepare/$(PKG_NAME)
	sed -i -e 's/__COMPILED_VERSION_VARIABLE__/0.4.9/g' $(PKG_BUILD_DIR)/htdocs/luci-static/resources/view/nexusand/main.js
	cp $(PKG_BUILD_DIR)/htdocs/luci-static/resources/view/nexusand/main.js $(PKG_BUILD_DIR)/htdocs/luci-static/resources/view/nexusand/main_049.js
endef

include $(TOPDIR)/feeds/luci/luci.mk

# call BuildPackage - OpenWrt buildroot signature
