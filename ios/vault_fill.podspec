Pod::Spec.new do |s|
  s.name             = 'vault_fill'
  s.version          = '0.3.0'
  s.summary          = 'Screen protection and install markers for vault_fill.'
  s.description      = 'Native helpers for the vault_fill Flutter package.'
  s.homepage         = 'https://github.com/abdullahawan123/Vault-Fill-Flutter-Package'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Abdullah Awan' => 'https://github.com/abdullahawan123' }
  s.source           = { :path => '.' }
  s.source_files     = 'vault_fill/Sources/vault_fill/**/*.swift'
  s.dependency 'Flutter'
  s.platform         = :ios, '13.0'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version    = '5.0'
  s.resource_bundles = { 'vault_fill_privacy' => ['vault_fill/Sources/vault_fill/PrivacyInfo.xcprivacy'] }
end
