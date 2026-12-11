package backend.update;

/** 远端内容包：zip 整包与逐文件清单二选一，两套信息都来自 update.json。 */
typedef RemotePack = {
	var path:String;
	var name:String;
	var version:String;
	/** 整包 zip 的地址与大小；没提供时为 null / 0。 */
	var zipUrl:String;
	var zipSize:Int;
	/** 逐文件清单地址（含 base）；没提供时为 null。 */
	var filesUrl:String;
	/** 逐文件总字节数，UI 用来显示体积。 */
	var filesSize:Int;
	var notes:String;
}

/** 安装方式：逐文件只拉变更，整包一次请求但体积大。 */
enum PackDownloadMode
{
	PER_FILE;
	ZIP_ARCHIVE;
}
