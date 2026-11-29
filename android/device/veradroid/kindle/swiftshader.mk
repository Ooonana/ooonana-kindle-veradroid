# On-demand per-process CPU GLES 2.0 (SwiftShader Subzero) for allowlisted apps (e.g. JD Reader).
# Inherited only by >= 512 MB products (never by veradroid_base.mk or 256 MB products) so AOSP's
# import-nodes cache cannot leak SwiftShader packages across products in the same build invocation.
ifneq ($(wildcard external/swiftshader/Android.mk),)
PRODUCT_PACKAGES += \
    libEGL_swiftshader \
    libGLESv1_CM_swiftshader \
    libGLESv2_swiftshader

PRODUCT_COPY_FILES += \
    device/veradroid/kindle/vd_swgl.list:system/etc/vd_swgl.list
endif
