# Installs this directory as the "org.arcos.shell" Plasma/Shell KPackage.
#
# STATUS: the plasma_install_package(<path> <id> shells plasma) call mirrors the one in
# plasma-workspace's own shell/package/CMakeLists.txt for org.kde.plasma.desktop. Not
# verified against this project's actual KF6Package version — check the macro's real
# signature in /usr/lib*/cmake/KF6Package/KF6PackageMacros.cmake on the build machine
# before relying on this.
plasma_install_package(. org.arcos.shell shells plasma)
