// Appended to unarchive.m so archiving uses its existing libarchive headers.
BOOL GPPackCopy(NSURL *root, NSURL *output) {
    struct archive *writer=archive_write_new();
    if (!writer) return NO;
    BOOL ok=archive_write_set_format_zip(writer)==ARCHIVE_OK &&
        archive_write_open_filename(writer,output.fileSystemRepresentation)==ARCHIVE_OK;
    NSFileManager *fm=NSFileManager.defaultManager;
    __block BOOL readError=NO;
    NSDirectoryEnumerator *it=[fm enumeratorAtURL:root includingPropertiesForKeys:nil options:0 errorHandler:^BOOL(NSURL *u,NSError *e){readError=YES;return NO;}];
    int files=0;
    for (NSURL *url in it) {
        if (!ok) break;
        @autoreleasepool {
            NSDictionary *attrs=[fm attributesOfItemAtPath:url.path error:nil];
            if ([attrs[NSFileType] isEqualToString:NSFileTypeDirectory]) continue;
            if (![attrs[NSFileType] isEqualToString:NSFileTypeRegular]) {ok=NO;break;}
            NSString *name=[url.path substringFromIndex:root.path.length+1];
            if (![name hasPrefix:@"Payload/"]) {ok=NO;break;}
            NSData *bytes=[NSData dataWithContentsOfURL:url options:NSDataReadingMappedIfSafe error:nil];
            if (!bytes) {ok=NO;break;}
            struct archive_entry *e=archive_entry_new();
            archive_entry_set_pathname(e,name.UTF8String);
            archive_entry_set_filetype(e,AE_IFREG);
            archive_entry_set_perm(e,[attrs[NSFilePosixPermissions] intValue]&0111 ? 0755:0644);
            archive_entry_set_size(e,bytes.length);
            ok=archive_write_header(writer,e)==ARCHIVE_OK &&
                (!bytes.length || archive_write_data(writer,bytes.bytes,bytes.length)==(la_ssize_t)bytes.length) &&
                archive_write_finish_entry(writer)==ARCHIVE_OK;
            archive_entry_free(e);
            files++;
        }
    }
    int status=archive_write_close(writer);
    archive_write_free(writer);
    return ok && !readError && files>0 && status==ARCHIVE_OK;
}
