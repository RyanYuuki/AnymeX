Pod::Spec.new do |s|
  s.name             = 'anymex_unrar'
  s.version          = '0.0.1'
  s.summary          = 'Cross-platform UnRAR FFI plugin wrapping RARLab libunrar.'
  s.description      = 'Cross-platform UnRAR FFI plugin wrapping RARLab libunrar for CBR/RAR extraction.'
  s.homepage         = 'https://github.com/RyanYuuki/AnymeX'
  s.license          = { :file => '../src/unrar/license.txt' }
  s.author           = { 'AnymeX' => 'https://github.com/RyanYuuki/AnymeX' }

  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*.{h,cpp}'
  s.public_header_files = 'Classes/**/*.h'
  s.dependency 'Flutter'
  s.platform = :ios, '12.0'
  s.libraries = 'c++'

  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386',
    'HEADER_SEARCH_PATHS' => '"$(PODS_TARGET_SRCROOT)/../src" "$(PODS_TARGET_SRCROOT)/../src/unrar"',
    'GCC_PREPROCESSOR_DEFINITIONS' => '$(inherited) RARDLL=1 RAR_SMP=1 SILENT=1 _FILE_OFFSET_BITS=64 _LARGEFILE_SOURCE=1',
    'CLANG_CXX_LANGUAGE_STANDARD' => 'c++11',
    'OTHER_CPLUSPLUSFLAGS' => '$(inherited) -Wno-logical-op-parentheses -Wno-switch -Wno-dangling-else'
  }
end
